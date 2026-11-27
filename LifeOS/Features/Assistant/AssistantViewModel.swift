import Foundation
import Observation

/// Estado del asistente: el resumen del día, las propuestas de plan y la
/// preferencia de compartir bienestar.
@Observable
final class AssistantViewModel {
    enum Status: Equatable {
        /// Sin configuración de la nube.
        case unavailable
        case idle
        case loading
        case loaded(AssistantSummary)
        case failed(String)
    }

    enum PlanStatus: Equatable {
        case idle
        case loading
        case loaded(note: String, items: [ReviewedProposal])
        case applied(added: Int, skipped: Int)
        case failed(String)
    }

    static let wellnessKey = "lifeos.assistant.includeWellness"

    private(set) var status: Status
    private(set) var planStatus: PlanStatus = .idle
    private(set) var selectedProposalIDs: Set<Int> = []
    private(set) var sharesWellness: Bool

    private let service: any AssistantService
    private let defaults: UserDefaults
    /// Datos actuales; recibe si se incluye el bienestar.
    private let makeSnapshot: (Bool) -> AssistantSnapshot
    /// Guarda en la agenda los bloques que el usuario confirmó.
    private let addBlocks: ([TimeBlock]) throws -> Void
    /// Día para el que se generó el plan mostrado.
    private var planDay: LocalDay?

    init(
        service: any AssistantService,
        defaults: UserDefaults = .standard,
        makeSnapshot: @escaping (Bool) -> AssistantSnapshot,
        addBlocks: @escaping ([TimeBlock]) throws -> Void = { _ in }
    ) {
        self.service = service
        self.defaults = defaults
        self.makeSnapshot = makeSnapshot
        self.addBlocks = addBlocks
        self.sharesWellness = defaults.bool(forKey: Self.wellnessKey)
        self.status = service.isConfigured ? .idle : .unavailable
    }

    /// Ver D-013.
    nonisolated deinit {}

    var isAvailable: Bool { status != .unavailable }
    var isLoading: Bool { status == .loading }
    var isPlanning: Bool { planStatus == .loading }

    /// Preferencia "Compartir energía, ánimo y estrés". Desactivada por defecto.
    var includeWellness: Bool {
        get { sharesWellness }
        set {
            sharesWellness = newValue
            defaults.set(newValue, forKey: Self.wellnessKey)
        }
    }

    // MARK: - Resumen

    func requestSummary() async {
        guard service.isConfigured else {
            status = .unavailable
            return
        }
        guard !isLoading else { return }
        status = .loading
        do {
            let summary = try await service.dailySummary(for: makeSnapshot(sharesWellness).context)
            status = .loaded(summary)
        } catch {
            status = .failed(Self.message(for: error))
        }
    }

    // MARK: - Propuestas de plan

    func requestPlan() async {
        guard service.isConfigured else {
            planStatus = .failed(String(localized: "El asistente necesita una cuenta. Configúrala en Ajustes → Cuenta."))
            return
        }
        guard !isPlanning else { return }
        planStatus = .loading
        selectedProposalIDs = []
        let snapshot = makeSnapshot(sharesWellness)
        do {
            let plan = try await service.planDay(for: snapshot.context)
            let items = PlanProposalValidator.review(
                plan.proposals,
                tasksByRef: snapshot.tasksByRef,
                blocks: snapshot.todayBlocks,
                window: snapshot.dayWindow,
                nowMinute: snapshot.nowMinute
            )
            planDay = snapshot.today
            // Las válidas empiezan marcadas; el usuario decide cuáles quedan.
            selectedProposalIDs = Set(items.filter(\.isValid).map(\.id))
            planStatus = .loaded(note: plan.note, items: items)
        } catch {
            planStatus = .failed(Self.message(for: error))
        }
    }

    func isSelected(_ item: ReviewedProposal) -> Bool {
        selectedProposalIDs.contains(item.id)
    }

    /// Solo las propuestas válidas se pueden marcar.
    func toggle(_ item: ReviewedProposal) {
        guard item.isValid else { return }
        if selectedProposalIDs.contains(item.id) {
            selectedProposalIDs.remove(item.id)
        } else {
            selectedProposalIDs.insert(item.id)
        }
    }

    /// Añade a la agenda de hoy las propuestas marcadas. Antes vuelve a
    /// comprobar cada una con la agenda actual, por si cambió mientras tanto.
    func applySelectedProposals() {
        guard case .loaded(_, let items) = planStatus else { return }
        let fresh = makeSnapshot(false)
        guard fresh.today == planDay else {
            planStatus = .failed(String(localized: "El día cambió. Pide un plan nuevo."))
            selectedProposalIDs = []
            return
        }

        var accepted: [ClosedRange<Int>] = []
        var blocks: [TimeBlock] = []
        var skipped = 0
        for item in items where selectedProposalIDs.contains(item.id) && item.isValid {
            let issue = PlanProposalValidator.timingIssue(
                start: item.startMinute, end: item.endMinute,
                window: fresh.dayWindow, nowMinute: fresh.nowMinute,
                blocks: fresh.todayBlocks, accepted: accepted
            )
            if issue == nil,
               let block = try? TimeBlock(
                   day: fresh.today, title: item.title, kind: item.kind,
                   startMinute: item.startMinute, endMinute: item.endMinute
               ) {
                blocks.append(block)
                accepted.append(item.startMinute...item.endMinute)
            } else {
                skipped += 1
            }
        }

        do {
            if !blocks.isEmpty {
                try addBlocks(blocks)
            }
            selectedProposalIDs = []
            planStatus = .applied(added: blocks.count, skipped: skipped)
        } catch {
            planStatus = .failed(String(localized: "No se pudieron añadir los bloques. Inténtalo de nuevo."))
        }
    }

    func resetPlan() {
        guard !isPlanning else { return }
        planStatus = .idle
        selectedProposalIDs = []
        planDay = nil
    }

    // MARK: - Mensajes

    private static func message(for error: Error) -> String {
        switch error as? AssistantError {
        case .notSignedIn:
            String(localized: "Inicia sesión en Ajustes → Cuenta para usar el asistente.")
        case .limitReached:
            String(localized: "Llegaste al límite de consultas de hoy. Mañana podrás volver a usar el asistente.")
        case .notConfigured:
            String(localized: "El asistente necesita una cuenta. Configúrala en Ajustes → Cuenta.")
        default:
            String(localized: "No se pudo contactar al asistente. Revisa tu conexión e inténtalo de nuevo.")
        }
    }
}
