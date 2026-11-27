import XCTest
@testable import LifeOS

@MainActor
final class ChatActionResolverTests: XCTestCase {
    private func proposal(_ type: String, _ configure: (inout ChatProposal) -> Void = { _ in }) -> ChatProposal {
        var proposal = ChatProposal(type: type)
        configure(&proposal)
        return proposal
    }

    private func resolve(_ proposals: [ChatProposal], pending: [String] = ["Correr"]) throws -> [ChatAction] {
        ChatActionResolver.resolve(proposals, tasksByRef: ["t1": try TaskItem(title: "Ensayo")], pendingHabits: pending)
    }

    func test_createTask_normalizesValues() throws {
        let actions = try resolve([
            proposal("create_task") { $0.title = "  Leer  "; $0.priority = "urgent"; $0.estimatedMinutes = 2 },
            proposal("create_task") { $0.title = "Estudiar"; $0.priority = "high"; $0.estimatedMinutes = 60; $0.dueToday = true },
            proposal("create_task") { $0.title = "   " }
        ])

        XCTAssertEqual(actions, [
            .createTask(title: "Leer", priority: "medium", estimatedMinutes: nil, dueToday: false),
            .createTask(title: "Estudiar", priority: "high", estimatedMinutes: 60, dueToday: true)
        ])
    }

    func test_scheduleBlock_usesTaskTitleOrGivenTitle() throws {
        let actions = try resolve([
            proposal("schedule_block") { $0.ref = "t1"; $0.startMinute = 720; $0.endMinute = 780 },
            proposal("schedule_block") { $0.title = "Paseo"; $0.kind = "exercise"; $0.startMinute = 800; $0.endMinute = 830 },
            proposal("schedule_block") { $0.title = "Comida"; $0.kind = "class"; $0.startMinute = 840; $0.endMinute = 900 },
            proposal("schedule_block") { $0.ref = "t9"; $0.startMinute = 900; $0.endMinute = 960 },
            proposal("schedule_block") { $0.ref = "t1" }
        ])

        XCTAssertEqual(actions, [
            .scheduleBlock(title: "Ensayo", kind: "study", startMinute: 720, endMinute: 780),
            .scheduleBlock(title: "Paseo", kind: "exercise", startMinute: 800, endMinute: 830),
            .scheduleBlock(title: "Comida", kind: "personal", startMinute: 840, endMinute: 900)
        ])
    }

    func test_habitsAndCheckIn_onlyWithValidData() throws {
        let actions = try resolve([
            proposal("complete_habit") { $0.habit = "Correr" },
            proposal("complete_habit") { $0.habit = "Meditar" },
            proposal("check_in") { $0.energy = 2; $0.mood = 4; $0.stress = 5; $0.sleepHours = 30 },
            proposal("check_in") { $0.energy = 0; $0.mood = 4; $0.stress = 5 },
            proposal("desconocida")
        ])

        XCTAssertEqual(actions, [
            .completeHabit(name: "Correr"),
            .checkIn(energy: 2, mood: 4, stress: 5, sleepHours: nil)
        ])
    }

    func test_atMostFourActions() throws {
        let many = (1...6).map { index in proposal("create_task") { $0.title = "T\(index)" } }

        XCTAssertEqual(try resolve(many).count, ChatActionResolver.maxActions)
    }
}
