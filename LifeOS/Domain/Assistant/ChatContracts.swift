import Foundation

// Conversación con Choppa (D-035). La conversación se guarda solo en el
// iPhone; a la IA se envían únicamente los últimos mensajes y el contexto
// mínimo de siempre (D-028).

nonisolated enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
}

/// Un turno tal como se envía al servidor: solo el rol y el texto.
nonisolated struct ChatTurn: Encodable, Equatable, Sendable {
    let role: ChatRole
    let text: String
}

/// Acción concreta que Choppa propone. Ya no depende de referencias ("t1"):
/// se guarda con los datos necesarios para aplicarla.
nonisolated enum ChatAction: Codable, Equatable, Sendable {
    /// `priority`: "low", "medium" o "high".
    case createTask(title: String, priority: String, estimatedMinutes: Int?, dueToday: Bool)
    /// `kind`: valor de `BlockKind`.
    case scheduleBlock(title: String, kind: String, startMinute: Int, endMinute: Int)
    case completeHabit(name: String)
    case checkIn(energy: Int, mood: Int, stress: Int, sleepHours: Double?)
}

nonisolated enum ChatActionState: Codable, Equatable, Sendable {
    case pending
    case applied
    case dismissed
    case failed(String)
}

nonisolated struct ChatActionItem: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let action: ChatAction
    var state: ChatActionState

    init(id: UUID = UUID(), action: ChatAction, state: ChatActionState = .pending) {
        self.id = id
        self.action = action
        self.state = state
    }
}

nonisolated struct ChatMessage: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let role: ChatRole
    let text: String
    let createdAt: Date
    var actions: [ChatActionItem]

    init(id: UUID = UUID(), role: ChatRole, text: String, createdAt: Date, actions: [ChatActionItem] = []) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.actions = actions
    }
}

/// Propuesta tal como llega del servidor, antes de resolverla.
nonisolated struct ChatProposal: Equatable, Sendable {
    var type: String
    var ref: String?
    var title: String?
    var priority: String?
    var estimatedMinutes: Int?
    var dueToday: Bool?
    var startMinute: Int?
    var endMinute: Int?
    var kind: String?
    var habit: String?
    var energy: Int?
    var mood: Int?
    var stress: Int?
    var sleepHours: Double?

    init(type: String) {
        self.type = type
    }
}

nonisolated struct ChatReply: Equatable, Sendable {
    let text: String
    let proposals: [ChatProposal]
    let remainingToday: Int?
}

/// Guarda la conversación en el dispositivo.
@MainActor
protocol ChatStore {
    func load() throws -> [ChatMessage]
    func save(_ messages: [ChatMessage]) throws
    func clear() throws
}

/// Convierte las propuestas del servidor en acciones concretas y descarta las
/// que no tienen sentido. Lógica pura (D-035).
nonisolated enum ChatActionResolver {
    static let maxActions = 4
    static let blockKinds: Set<BlockKind> = [.work, .study, .personal, .exercise, .rest]

    static func resolve(
        _ proposals: [ChatProposal],
        tasksByRef: [String: TaskItem],
        pendingHabits: [String]
    ) -> [ChatAction] {
        var actions: [ChatAction] = []
        for proposal in proposals {
            guard actions.count < maxActions, let action = resolve(proposal, tasksByRef: tasksByRef, pendingHabits: pendingHabits) else {
                continue
            }
            actions.append(action)
        }
        return actions
    }

    private static func resolve(
        _ proposal: ChatProposal,
        tasksByRef: [String: TaskItem],
        pendingHabits: [String]
    ) -> ChatAction? {
        switch proposal.type {
        case "create_task":
            guard let title = proposal.title?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty, title.count <= TaskItem.maxTitleLength else { return nil }
            let priority = proposal.priority.flatMap { ["low", "medium", "high"].contains($0) ? $0 : nil } ?? "medium"
            let minutes = proposal.estimatedMinutes.flatMap { (5...1440).contains($0) ? $0 : nil }
            return .createTask(title: title, priority: priority, estimatedMinutes: minutes, dueToday: proposal.dueToday ?? false)

        case "schedule_block":
            guard let start = proposal.startMinute, let end = proposal.endMinute else { return nil }
            let title: String
            let defaultKind: BlockKind
            if let ref = proposal.ref, let task = tasksByRef[ref] {
                title = PlanProposalValidator.blockTitle(for: task.title)
                defaultKind = .study
            } else if let given = proposal.title?.trimmingCharacters(in: .whitespacesAndNewlines), !given.isEmpty {
                title = PlanProposalValidator.blockTitle(for: given)
                defaultKind = .personal
            } else {
                return nil
            }
            let kind = proposal.kind.flatMap(BlockKind.init(rawValue:)).flatMap { blockKinds.contains($0) ? $0 : nil } ?? defaultKind
            return .scheduleBlock(title: title, kind: kind.rawValue, startMinute: start, endMinute: end)

        case "complete_habit":
            guard let name = proposal.habit, pendingHabits.contains(name) else { return nil }
            return .completeHabit(name: name)

        case "check_in":
            guard let energy = proposal.energy, let mood = proposal.mood, let stress = proposal.stress,
                  [energy, mood, stress].allSatisfy({ (1...5).contains($0) }) else { return nil }
            let sleep = proposal.sleepHours.flatMap { (0...24).contains($0) ? $0 : nil }
            return .checkIn(energy: energy, mood: mood, stress: stress, sleepHours: sleep)

        default:
            return nil
        }
    }
}
