import XCTest
@testable import LifeOS

/// Asistente falso: devuelve un resumen, un plan, una respuesta de chat o el
/// error indicado, sin red.
nonisolated final class FakeAssistantService: AssistantService {
    let configured: Bool
    var error: AssistantError?
    var plan = AssistantPlan(note: "", proposals: [], remainingToday: 18)
    var chatReply = ChatReply(text: "¡Claro!", proposals: [], remainingToday: 17)
    private(set) var receivedContexts: [AssistantContext] = []
    private(set) var receivedTurns: [[ChatTurn]] = []

    init(configured: Bool = true, error: AssistantError? = nil) {
        self.configured = configured
        self.error = error
    }

    @MainActor var isConfigured: Bool { configured }

    @MainActor func dailySummary(for context: AssistantContext) async throws -> AssistantSummary {
        receivedContexts.append(context)
        if let error { throw error }
        return AssistantSummary(text: "Un día tranquilo.", remainingToday: 19, generatedAt: Date())
    }

    @MainActor func planDay(for context: AssistantContext) async throws -> AssistantPlan {
        receivedContexts.append(context)
        if let error { throw error }
        return plan
    }

    @MainActor func chat(turns: [ChatTurn], context: AssistantContext) async throws -> ChatReply {
        receivedTurns.append(turns)
        receivedContexts.append(context)
        if let error { throw error }
        return chatReply
    }
}

/// Agenda simulada que el ViewModel lee y en la que añade bloques.
@MainActor
final class FakeAgenda {
    var blocks: [TimeBlock] = []
    var tasks: [TaskItem] = []
}

@MainActor
final class AssistantViewModelTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// 15 de enero de 2027, 08:00 GMT.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func defaults() throws -> UserDefaults {
        let name = "lifeos.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    private func makeSUT(
        _ service: FakeAssistantService,
        agenda: FakeAgenda? = nil,
        defaults: UserDefaults
    ) -> AssistantViewModel {
        // El valor por defecto se crea aquí y no en la firma: un argumento por
        // defecto se evalúa fuera del actor principal (Swift 6).
        let agenda = agenda ?? FakeAgenda()
        let calendar = self.calendar
        let now = self.now
        let checkIn = try? WellnessCheckIn(day: LocalDay(now, calendar: calendar), energy: 3, mood: 3, stress: 3)
        return AssistantViewModel(service: service, defaults: defaults) { includeWellness in
            AssistantContextBuilder.make(
                pendingTasks: agenda.tasks, todayBlocks: agenda.blocks, dayWindow: 420...1380,
                habitsToday: [], wellnessToday: checkIn, includeWellness: includeWellness,
                now: now, calendar: calendar
            )
        } addBlocks: { blocks in
            agenda.blocks.append(contentsOf: blocks)
        }
    }

    // MARK: - Resumen

    func test_unconfigured_isUnavailable() async throws {
        let viewModel = makeSUT(FakeAssistantService(configured: false), defaults: try defaults())

        await viewModel.requestSummary()

        XCTAssertEqual(viewModel.status, .unavailable)
        XCTAssertFalse(viewModel.isAvailable)
    }

    func test_success_showsSummary() async throws {
        let viewModel = makeSUT(FakeAssistantService(), defaults: try defaults())

        await viewModel.requestSummary()

        guard case .loaded(let summary) = viewModel.status else { return XCTFail("Debería mostrar el resumen") }
        XCTAssertEqual(summary.text, "Un día tranquilo.")
        XCTAssertEqual(summary.remainingToday, 19)
    }

    func test_errors_showFriendlyMessages() async throws {
        for error in [AssistantError.notSignedIn, .limitReached, .unavailable] {
            let viewModel = makeSUT(FakeAssistantService(error: error), defaults: try defaults())

            await viewModel.requestSummary()
            await viewModel.requestPlan()

            guard case .failed(let message) = viewModel.status,
                  case .failed(let planMessage) = viewModel.planStatus else { return XCTFail("Debería fallar: \(error)") }
            XCTAssertFalse(message.isEmpty)
            XCTAssertEqual(message, planMessage)
        }
    }

    func test_wellness_isOffByDefault_andRemembered() async throws {
        let store = try defaults()
        let service = FakeAssistantService()
        let viewModel = makeSUT(service, defaults: store)

        await viewModel.requestSummary()
        XCTAssertNil(service.receivedContexts.last?.wellness)

        viewModel.includeWellness = true
        await viewModel.requestPlan()
        XCTAssertNotNil(service.receivedContexts.last?.wellness)

        XCTAssertTrue(makeSUT(FakeAssistantService(), defaults: store).includeWellness)
    }

    // MARK: - Plan

    private func agendaWithTaskAndClass() throws -> FakeAgenda {
        let agenda = FakeAgenda()
        agenda.tasks = [try TaskItem(title: "Ensayo", now: now)]
        agenda.blocks = [try TimeBlock(day: LocalDay(now, calendar: calendar), title: "Clase",
                                       kind: .classSession, startMinute: 540, endMinute: 660)]
        return agenda
    }

    private func proposals() -> [PlanProposal] {
        [
            PlanProposal(type: .task, ref: "t1", kind: .study, startMinute: 720, endMinute: 780, reason: "Tras la clase"),
            PlanProposal(type: .rest, ref: nil, kind: nil, startMinute: 780, endMinute: 795, reason: "Pausa"),
            PlanProposal(type: .task, ref: "t1", kind: nil, startMinute: 600, endMinute: 630, reason: "Choca")
        ]
    }

    func test_plan_reviewsProposals_andPreselectsOnlyValidOnes() async throws {
        let service = FakeAssistantService()
        service.plan = AssistantPlan(note: "Día ligero.", proposals: proposals(), remainingToday: 18)
        let viewModel = makeSUT(service, agenda: try agendaWithTaskAndClass(), defaults: try defaults())

        await viewModel.requestPlan()

        guard case .loaded(let note, let items) = viewModel.planStatus else { return XCTFail("Debería mostrar el plan") }
        XCTAssertEqual(note, "Día ligero.")
        XCTAssertEqual(items.map(\.issue), [nil, nil, .overlapsBlock("Clase")])
        XCTAssertEqual(viewModel.selectedProposalIDs, [0, 1])

        viewModel.toggle(items[2]) // inválida: no se puede marcar
        viewModel.toggle(items[1]) // desmarca el descanso
        XCTAssertEqual(viewModel.selectedProposalIDs, [0])
    }

    func test_apply_addsOnlySelectedBlocks() async throws {
        let service = FakeAssistantService()
        service.plan = AssistantPlan(note: "", proposals: proposals(), remainingToday: 18)
        let agenda = try agendaWithTaskAndClass()
        let viewModel = makeSUT(service, agenda: agenda, defaults: try defaults())
        await viewModel.requestPlan()
        guard case .loaded(_, let items) = viewModel.planStatus else { return XCTFail("Debería mostrar el plan") }
        viewModel.toggle(items[1]) // solo queda la tarea

        viewModel.applySelectedProposals()

        XCTAssertEqual(viewModel.planStatus, .applied(added: 1, skipped: 0))
        XCTAssertEqual(agenda.blocks.count, 2)
        let added = try XCTUnwrap(agenda.blocks.last)
        XCTAssertEqual(added.title, "Ensayo")
        XCTAssertEqual(added.kind, .study)
        XCTAssertEqual(added.startMinute, 720)
        XCTAssertEqual(added.endMinute, 780)
    }

    func test_apply_skipsProposalsThatNoLongerFit() async throws {
        let service = FakeAssistantService()
        service.plan = AssistantPlan(note: "", proposals: proposals(), remainingToday: 18)
        let agenda = try agendaWithTaskAndClass()
        let viewModel = makeSUT(service, agenda: agenda, defaults: try defaults())
        await viewModel.requestPlan()

        // Mientras revisabas, añadiste un bloque a las 12:00.
        agenda.blocks.append(try TimeBlock(day: LocalDay(now, calendar: calendar), title: "Comida",
                                           kind: .personal, startMinute: 720, endMinute: 760))
        viewModel.applySelectedProposals()

        XCTAssertEqual(viewModel.planStatus, .applied(added: 1, skipped: 1))
        XCTAssertEqual(agenda.blocks.map(\.title).sorted(), ["Clase", "Comida", "Descanso"])
    }

    func test_reset_clearsThePlan() async throws {
        let service = FakeAssistantService()
        service.plan = AssistantPlan(note: "", proposals: proposals(), remainingToday: 18)
        let viewModel = makeSUT(service, agenda: try agendaWithTaskAndClass(), defaults: try defaults())
        await viewModel.requestPlan()

        viewModel.resetPlan()

        XCTAssertEqual(viewModel.planStatus, .idle)
        XCTAssertTrue(viewModel.selectedProposalIDs.isEmpty)
    }
}
