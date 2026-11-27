import Foundation
import Observation

/// Cómo se aplica cada acción del chat. Las implementa `AppModels` con los
/// mismos ViewModels que usa el resto de la app, así las reglas son idénticas.
struct ChatActionHandlers {
    var createTask: (_ title: String, _ priority: TaskPriority, _ estimatedMinutes: Int?, _ dueToday: Bool) throws -> Void
    var addBlock: (TimeBlock) throws -> Void
    /// Devuelve `false` si el hábito no está pendiente hoy.
    var completeHabit: (_ name: String) -> Bool
    var checkIn: (_ energy: Int, _ mood: Int, _ stress: Int, _ sleepHours: Double?) throws -> Void

    static let none = ChatActionHandlers(
        createTask: { _, _, _, _ in },
        addBlock: { _ in },
        completeHabit: { _ in false },
        checkIn: { _, _, _, _ in }
    )
}

/// Conversación con Choppa (D-035).
@Observable
final class ChatViewModel {
    /// Mensajes anteriores que se envían como contexto de la conversación.
    static let maxTurnsSent = 12
    static let maxMessageLength = 1000

    private(set) var messages: [ChatMessage] = []
    var draft = ""
    private(set) var isSending = false
    private(set) var errorMessage: String?
    private(set) var remainingToday: Int?

    private let service: any AssistantService
    private let store: any ChatStore
    private let makeSnapshot: (Bool) -> AssistantSnapshot
    private let includeWellness: () -> Bool
    private let handlers: ChatActionHandlers
    private let now: () -> Date
    private var hasLoaded = false

    init(
        service: any AssistantService,
        store: any ChatStore,
        makeSnapshot: @escaping (Bool) -> AssistantSnapshot,
        includeWellness: @escaping () -> Bool,
        handlers: ChatActionHandlers,
        now: @escaping () -> Date = { Date() }
    ) {
        self.service = service
        self.store = store
        self.makeSnapshot = makeSnapshot
        self.includeWellness = includeWellness
        self.handlers = handlers
        self.now = now
    }

    /// Ver D-013.
    nonisolated deinit {}

    var isAvailable: Bool { service.isConfigured }

    var canSend: Bool {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return isAvailable && !isSending && !text.isEmpty && text.count <= Self.maxMessageLength
    }

    func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        messages = (try? store.load()) ?? []
    }

    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isAvailable, !isSending, !text.isEmpty else { return }
        guard text.count <= Self.maxMessageLength else {
            errorMessage = String(localized: "El mensaje es demasiado largo (máximo \(Self.maxMessageLength) caracteres).")
            return
        }

        draft = ""
        errorMessage = nil
        messages.append(ChatMessage(role: .user, text: text, createdAt: now()))
        persist()

        isSending = true
        defer { isSending = false }

        let snapshot = makeSnapshot(includeWellness())
        let turns = messages.suffix(Self.maxTurnsSent).map { ChatTurn(role: $0.role, text: $0.text) }
        do {
            let reply = try await service.chat(turns: Array(turns), context: snapshot.context)
            let actions = ChatActionResolver.resolve(
                reply.proposals,
                tasksByRef: snapshot.tasksByRef,
                pendingHabits: snapshot.context.habits.pending
            )
            messages.append(ChatMessage(
                role: .assistant,
                text: reply.text,
                createdAt: now(),
                actions: actions.map { ChatActionItem(action: $0) }
            ))
            remainingToday = reply.remainingToday
            persist()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Aplica una acción propuesta. Solo se ejecuta una vez: se mira el estado
    /// guardado, no la copia recibida (un doble toque o una acción ya
    /// descartada no deben aplicarse).
    func apply(_ item: ChatActionItem, in message: ChatMessage) {
        guard state(of: item.id, in: message.id) == .pending else { return }
        let result: ChatActionState
        do {
            result = try perform(item.action)
        } catch {
            result = .failed(String(localized: "No se pudo aplicar. Revisa los datos e inténtalo desde la app."))
        }
        update(item.id, in: message.id, to: result)
    }

    func dismiss(_ item: ChatActionItem, in message: ChatMessage) {
        guard state(of: item.id, in: message.id) == .pending else { return }
        update(item.id, in: message.id, to: .dismissed)
    }

    func clear() {
        messages = []
        errorMessage = nil
        try? store.clear()
    }

    // MARK: - Privado

    private func perform(_ action: ChatAction) throws -> ChatActionState {
        switch action {
        case let .createTask(title, priority, minutes, dueToday):
            try handlers.createTask(title, Self.priority(priority), minutes, dueToday)
            return .applied

        case let .scheduleBlock(title, kind, start, end):
            // La IA sugiere; la agenda decide (D-030).
            let fresh = makeSnapshot(false)
            if let issue = PlanProposalValidator.timingIssue(
                start: start, end: end, window: fresh.dayWindow, nowMinute: fresh.nowMinute,
                blocks: fresh.todayBlocks, accepted: []
            ) {
                return .failed(issue.message)
            }
            let block = try TimeBlock(
                day: fresh.today, title: title, kind: BlockKind(rawValue: kind) ?? .personal,
                startMinute: start, endMinute: end, now: now()
            )
            try handlers.addBlock(block)
            return .applied

        case let .completeHabit(name):
            return handlers.completeHabit(name)
                ? .applied
                : .failed(String(localized: "Ese hábito ya no está pendiente hoy."))

        case let .checkIn(energy, mood, stress, sleepHours):
            try handlers.checkIn(energy, mood, stress, sleepHours)
            return .applied
        }
    }

    /// Estado actual de una acción en la conversación.
    private func state(of itemID: UUID, in messageID: UUID) -> ChatActionState? {
        messages.first { $0.id == messageID }?
            .actions.first { $0.id == itemID }?
            .state
    }

    private func update(_ itemID: UUID, in messageID: UUID, to state: ChatActionState) {
        guard let messageIndex = messages.firstIndex(where: { $0.id == messageID }),
              let itemIndex = messages[messageIndex].actions.firstIndex(where: { $0.id == itemID }) else { return }
        messages[messageIndex].actions[itemIndex].state = state
        persist()
    }

    private func persist() {
        try? store.save(messages)
    }

    static func priority(_ name: String) -> TaskPriority {
        switch name {
        case "low": .low
        case "high": .high
        default: .medium
        }
    }

    private static func message(for error: Error) -> String {
        switch error as? AssistantError {
        case .notSignedIn:
            String(localized: "Inicia sesión en Ajustes → Cuenta para hablar con \(AssistantPersona.name).")
        case .limitReached:
            String(localized: "Llegaste al límite de consultas de hoy. Mañana podrás seguir conversando.")
        case .notConfigured:
            String(localized: "\(AssistantPersona.name) necesita una cuenta. Configúrala en Ajustes → Cuenta.")
        default:
            String(localized: "No se pudo contactar a \(AssistantPersona.name). Revisa tu conexión e inténtalo de nuevo.")
        }
    }
}
