import XCTest
@testable import LifeOS

/// Registra lo que el chat pidió aplicar.
@MainActor
final class ChatHandlerLog {
    var tasks: [String] = []
    var blocks: [TimeBlock] = []
    var habits: [String] = []
    var checkIns: [Int] = []
    var pendingHabits: Set<String> = ["Correr"]

    var handlers: ChatActionHandlers {
        ChatActionHandlers(
            createTask: { title, _, _, _ in self.tasks.append(title) },
            addBlock: { block in self.blocks.append(block) },
            completeHabit: { name in
                guard self.pendingHabits.remove(name) != nil else { return false }
                self.habits.append(name)
                return true
            },
            checkIn: { energy, _, _, _ in self.checkIns.append(energy) }
        )
    }
}

@MainActor
final class ChatViewModelTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// 15 de enero de 2027, 08:00 GMT.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeSUT(
        service: FakeAssistantService = FakeAssistantService(),
        store: InMemoryChatStore = InMemoryChatStore(),
        log: ChatHandlerLog? = nil,
        blocks: [TimeBlock] = []
    ) throws -> ChatViewModel {
        let log = log ?? ChatHandlerLog()
        let calendar = self.calendar
        let now = self.now
        let tasks = [try TaskItem(title: "Ensayo", now: now)]
        return ChatViewModel(
            service: service,
            store: store,
            makeSnapshot: { includeWellness in
                AssistantContextBuilder.make(
                    pendingTasks: tasks, todayBlocks: blocks, dayWindow: 420...1380, habitsToday: [],
                    wellnessToday: nil, includeWellness: includeWellness, now: now, calendar: calendar
                )
            },
            includeWellness: { false },
            handlers: log.handlers,
            now: { now }
        )
    }

    private func classBlock() throws -> TimeBlock {
        try TimeBlock(day: LocalDay(now, calendar: calendar), title: "Clase", kind: .classSession,
                      startMinute: 540, endMinute: 660)
    }

    func test_send_addsBothMessages_andSavesThem() async throws {
        let store = InMemoryChatStore()
        let viewModel = try makeSUT(store: store)
        viewModel.draft = "  ¿Cómo va mi día?  "

        await viewModel.send()

        XCTAssertEqual(viewModel.messages.map(\.role), [.user, .assistant])
        XCTAssertEqual(viewModel.messages.first?.text, "¿Cómo va mi día?")
        XCTAssertEqual(viewModel.draft, "")
        XCTAssertEqual(viewModel.remainingToday, 17)
        XCTAssertEqual(try store.load().count, 2)
    }

    func test_send_includesOnlyTheRecentTurns() async throws {
        let service = FakeAssistantService()
        let old = (0..<20).map { ChatMessage(role: $0.isMultiple(of: 2) ? .user : .assistant, text: "m\($0)", createdAt: now) }
        let viewModel = try makeSUT(service: service, store: InMemoryChatStore(messages: old))
        viewModel.load()
        viewModel.draft = "Nuevo"

        await viewModel.send()

        let turns = try XCTUnwrap(service.receivedTurns.last)
        XCTAssertEqual(turns.count, ChatViewModel.maxTurnsSent)
        XCTAssertEqual(turns.last, ChatTurn(role: .user, text: "Nuevo"))
    }

    func test_send_error_keepsTheMessage_andExplains() async throws {
        let viewModel = try makeSUT(service: FakeAssistantService(error: .limitReached))
        viewModel.draft = "Hola"

        await viewModel.send()

        XCTAssertEqual(viewModel.messages.map(\.role), [.user])
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_emptyTooLongOrUnconfigured_isNotSent() async throws {
        let service = FakeAssistantService()
        let viewModel = try makeSUT(service: service)

        viewModel.draft = "   "
        await viewModel.send()
        viewModel.draft = String(repeating: "a", count: ChatViewModel.maxMessageLength + 1)
        XCTAssertFalse(viewModel.canSend)
        await viewModel.send()
        XCTAssertNotNil(viewModel.errorMessage)

        let offline = try makeSUT(service: FakeAssistantService(configured: false))
        offline.draft = "Hola"
        await offline.send()

        XCTAssertTrue(service.receivedTurns.isEmpty)
        XCTAssertTrue(viewModel.messages.isEmpty)
        XCTAssertTrue(offline.messages.isEmpty)
    }

    func test_reply_actionsAreResolvedWithTheTaskTitle() async throws {
        let service = FakeAssistantService()
        var block = ChatProposal(type: "schedule_block")
        block.ref = "t1"
        block.startMinute = 720
        block.endMinute = 780
        var task = ChatProposal(type: "create_task")
        task.title = "Leer"
        service.chatReply = ChatReply(text: "Te dejo dos propuestas.", proposals: [task, block], remainingToday: 16)
        let viewModel = try makeSUT(service: service)
        viewModel.draft = "Organiza mi día"

        await viewModel.send()

        XCTAssertEqual(viewModel.messages.last?.actions.map(\.action), [
            .createTask(title: "Leer", priority: "medium", estimatedMinutes: nil, dueToday: false),
            .scheduleBlock(title: "Ensayo", kind: "study", startMinute: 720, endMinute: 780)
        ])
        XCTAssertEqual(viewModel.messages.last?.actions.map(\.state), [.pending, .pending])
    }

    private func message(with actions: [ChatAction]) -> ChatMessage {
        ChatMessage(role: .assistant, text: "Propuesta", createdAt: now, actions: actions.map { ChatActionItem(action: $0) })
    }

    func test_apply_runsOnce_andMarksApplied() throws {
        let store = InMemoryChatStore()
        let log = ChatHandlerLog()
        let original = message(with: [.createTask(title: "Leer", priority: "high", estimatedMinutes: nil, dueToday: false)])
        store.messagesForTests(original)
        let viewModel = try makeSUT(store: store, log: log)
        viewModel.load()
        let current = try XCTUnwrap(viewModel.messages.first)

        viewModel.apply(current.actions[0], in: current)
        viewModel.apply(current.actions[0], in: current)

        XCTAssertEqual(log.tasks, ["Leer"])
        XCTAssertEqual(viewModel.messages.first?.actions.first?.state, .applied)
        XCTAssertEqual(try store.load().first?.actions.first?.state, .applied)
    }

    func test_apply_block_respectsTheAgenda() throws {
        let store = InMemoryChatStore()
        let log = ChatHandlerLog()
        store.messagesForTests(message(with: [
            .scheduleBlock(title: "Ensayo", kind: "study", startMinute: 600, endMinute: 700),
            .scheduleBlock(title: "Ensayo", kind: "study", startMinute: 720, endMinute: 780)
        ]))
        let viewModel = try makeSUT(store: store, log: log, blocks: [try classBlock()])
        viewModel.load()
        let current = try XCTUnwrap(viewModel.messages.first)

        viewModel.apply(current.actions[0], in: current)
        viewModel.apply(current.actions[1], in: current)

        XCTAssertEqual(viewModel.messages.first?.actions.first?.state, .failed(ProposalIssue.overlapsBlock("Clase").message))
        XCTAssertEqual(viewModel.messages.first?.actions.last?.state, .applied)
        XCTAssertEqual(log.blocks.map(\.startMinute), [720])
        XCTAssertEqual(log.blocks.first?.kind, .study)
    }

    func test_apply_habitAndCheckIn() throws {
        let store = InMemoryChatStore()
        let log = ChatHandlerLog()
        store.messagesForTests(message(with: [
            .completeHabit(name: "Correr"),
            .completeHabit(name: "Correr"),
            .checkIn(energy: 2, mood: 3, stress: 4, sleepHours: nil)
        ]))
        let viewModel = try makeSUT(store: store, log: log)
        viewModel.load()
        let current = try XCTUnwrap(viewModel.messages.first)

        for item in current.actions {
            viewModel.apply(item, in: current)
        }

        let states = try XCTUnwrap(viewModel.messages.first?.actions.map(\.state))
        XCTAssertEqual(states[0], .applied)
        guard case .failed = states[1] else { return XCTFail("Ya no estaba pendiente") }
        XCTAssertEqual(states[2], .applied)
        XCTAssertEqual(log.habits, ["Correr"])
        XCTAssertEqual(log.checkIns, [2])
    }

    func test_dismiss_andClear() throws {
        let store = InMemoryChatStore()
        let log = ChatHandlerLog()
        store.messagesForTests(message(with: [.completeHabit(name: "Correr")]))
        let viewModel = try makeSUT(store: store, log: log)
        viewModel.load()
        let current = try XCTUnwrap(viewModel.messages.first)

        viewModel.dismiss(current.actions[0], in: current)
        viewModel.apply(current.actions[0], in: current)

        XCTAssertEqual(viewModel.messages.first?.actions.first?.state, .dismissed)
        XCTAssertTrue(log.habits.isEmpty)

        viewModel.clear()
        XCTAssertTrue(viewModel.messages.isEmpty)
        XCTAssertEqual(try store.load(), [])
    }
}

extension InMemoryChatStore {
    /// Prepara una conversación guardada para las pruebas.
    @MainActor
    func messagesForTests(_ messages: ChatMessage...) {
        try? save(messages)
    }
}
