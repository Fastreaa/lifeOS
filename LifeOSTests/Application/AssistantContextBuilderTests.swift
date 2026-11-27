import XCTest
@testable import LifeOS

@MainActor
final class AssistantContextBuilderTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// 15 de enero de 2027, 08:00 GMT.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var today: LocalDay { LocalDay(now, calendar: calendar) }

    private func build(
        tasks: [TaskItem] = [],
        blocks: [TimeBlock] = [],
        habits: [HabitOverview] = [],
        wellness: WellnessCheckIn? = nil,
        includeWellness: Bool = false
    ) -> AssistantContext {
        snapshot(tasks: tasks, blocks: blocks, habits: habits, wellness: wellness, includeWellness: includeWellness).context
    }

    private func snapshot(
        tasks: [TaskItem] = [],
        blocks: [TimeBlock] = [],
        habits: [HabitOverview] = [],
        wellness: WellnessCheckIn? = nil,
        includeWellness: Bool = false
    ) -> AssistantSnapshot {
        AssistantContextBuilder.make(
            pendingTasks: tasks, todayBlocks: blocks, dayWindow: 420...1380,
            habitsToday: habits, wellnessToday: wellness, includeWellness: includeWellness,
            now: now, calendar: calendar
        )
    }

    func test_notes_areNeverSent() throws {
        let task = try TaskItem(title: "Ensayo", notes: "NOTA-PRIVADA-TAREA", now: now)
        let checkIn = try WellnessCheckIn(day: today, energy: 2, mood: 3, stress: 4,
                                          note: "NOTA-PRIVADA-BIENESTAR", now: now)

        let context = build(tasks: [task], wellness: checkIn, includeWellness: true)
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(context), encoding: .utf8))

        XCTAssertFalse(json.contains("NOTA-PRIVADA"))
        XCTAssertFalse(json.contains("\"note"))
    }

    func test_wellness_onlyWhenEnabledAndRecorded() throws {
        let checkIn = try WellnessCheckIn(day: today, energy: 2, mood: 3, stress: 4, now: now)

        XCTAssertNil(build(wellness: checkIn, includeWellness: false).wellness)
        XCTAssertNil(build(wellness: nil, includeWellness: true).wellness)
        XCTAssertEqual(build(wellness: checkIn, includeWellness: true).wellness,
                       AssistantWellnessInfo(energy: 2, mood: 3, stress: 4))
    }

    func test_tasks_flagDueTodayAndOverdue() throws {
        let dueToday = try TaskItem(title: "Hoy", priority: .high,
                                    dueDate: now.addingTimeInterval(3_600), estimatedMinutes: 45, now: now)
        let overdue = try TaskItem(title: "Atrasada", dueDate: now.addingTimeInterval(-2 * 86_400), now: now)

        let tasks = build(tasks: [dueToday, overdue]).tasks

        XCTAssertEqual(tasks[0], AssistantTaskInfo(ref: "t1", title: "Hoy", priority: "high", estimatedMinutes: 45,
                                                   dueToday: true, overdue: false))
        XCTAssertEqual(tasks[1].overdue, true)
        XCTAssertEqual(tasks[1].dueToday, false)
    }

    func test_limits_capTheAmountOfData() throws {
        let tasks = try (0..<40).map { try TaskItem(title: "T\($0)", now: now) }

        XCTAssertEqual(build(tasks: tasks).tasks.count, AssistantContextBuilder.maxTasks)
    }

    func test_blocks_andTimeFields() throws {
        let block = try TimeBlock(day: today, title: "Clase", kind: .classSession,
                                  startMinute: 540, endMinute: 660, now: now)

        let context = build(blocks: [block])

        XCTAssertEqual(context.blocks, [AssistantBlockInfo(title: "Clase", kind: "class", start: "09:00", end: "11:00")])
        XCTAssertEqual(context.date, today.description)
        XCTAssertEqual(context.nowMinute, 480)
        XCTAssertEqual(context.freeMinutes, 960 - 120)
        XCTAssertEqual(AssistantContextBuilder.clock(1440), "24:00")
    }

    func test_refs_mapBackToTheirTasks() throws {
        let first = try TaskItem(title: "Primera", now: now)
        let second = try TaskItem(title: "Segunda", now: now)

        let result = snapshot(tasks: [first, second])

        XCTAssertEqual(result.context.tasks.map(\.ref), ["t1", "t2"])
        XCTAssertEqual(result.tasksByRef["t1"]?.id, first.id)
        XCTAssertEqual(result.tasksByRef["t2"]?.id, second.id)
        XCTAssertEqual(result.nowMinute, 480)
        XCTAssertEqual(result.today, today)
    }
}
