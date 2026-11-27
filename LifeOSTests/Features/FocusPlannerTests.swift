import XCTest
@testable import LifeOS

@MainActor
final class FocusPlannerTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// 15 de enero de 2027, 08:00 GMT.
    private let morning = Date(timeIntervalSince1970: 1_800_000_000)
    private var night: Date { morning.addingTimeInterval(13 * 3_600) } // 21:00
    private var today: LocalDay { LocalDay(morning, calendar: calendar) }

    private func block(_ start: Int, _ end: Int, _ title: String = "Clase") throws -> TimeBlock {
        try TimeBlock(day: today, title: title, kind: .classSession, startMinute: start, endMinute: end)
    }

    private func habit(_ name: String, done: Bool = false) throws -> HabitOverview {
        let habit = try Habit(name: name)
        let progress = HabitProgress(habit: habit, completedDays: done ? [today] : [], today: today, calendar: calendar)
        return HabitOverview(habit: habit, progress: progress)
    }

    private func suggest(
        blocks: [TimeBlock] = [], tasks: [TaskItem] = [], habits: [HabitOverview] = [],
        checkIn: Bool = false, at date: Date? = nil
    ) -> FocusItem {
        FocusPlanner.suggest(blocks: blocks, pendingTasks: tasks, habitsToday: habits,
                             hasCheckInToday: checkIn, now: date ?? morning, calendar: calendar)
    }

    func test_blockInProgress_comesFirst() throws {
        let current = try block(450, 540)
        let task = try TaskItem(title: "Urgente", priority: .high, dueDate: morning, now: morning)

        XCTAssertEqual(suggest(blocks: [current], tasks: [task]), .currentBlock(current))
    }

    func test_blockStartingSoon_isAnnounced_butNotOneFarAway() throws {
        let soon = try block(500, 560)
        let later = try block(600, 660)

        XCTAssertEqual(suggest(blocks: [soon]), .nextBlock(soon, minutesUntil: 20))
        XCTAssertEqual(suggest(blocks: [later]), .allDone)
    }

    func test_atNight_checkInComesFirst_unlessAlreadyDone() throws {
        let habit = try habit("Leer")

        XCTAssertEqual(suggest(habits: [habit], at: night), .checkIn)
        XCTAssertEqual(suggest(habits: [habit], checkIn: true, at: night), .habit(habit))
    }

    func test_tasksWithDates_carriedOverBeforeDueToday() throws {
        let dueToday = try TaskItem(title: "Hoy", dueDate: morning.addingTimeInterval(3_600), now: morning)
        let carried = try TaskItem(title: "Ayer", dueDate: morning.addingTimeInterval(-86_400), now: morning)

        XCTAssertEqual(suggest(tasks: [dueToday, carried]), .task(carried, reason: .carriedOver))
        XCTAssertEqual(suggest(tasks: [dueToday]), .task(dueToday, reason: .dueToday))
    }

    func test_withoutDates_importantTaskThenHabitThenAnyTask() throws {
        let normal = try TaskItem(title: "Normal", now: morning)
        let important = try TaskItem(title: "Importante", priority: .high, now: morning)
        let habit = try habit("Correr")

        XCTAssertEqual(suggest(tasks: [normal, important], habits: [habit]), .task(important, reason: .important))
        XCTAssertEqual(suggest(tasks: [normal], habits: [habit]), .habit(habit))
        XCTAssertEqual(suggest(tasks: [normal]), .task(normal, reason: .next))
    }

    func test_completedHabitsAndEmptyDay_areAllDone() throws {
        XCTAssertEqual(suggest(habits: [try habit("Correr", done: true)]), .allDone)
    }

    func test_cardOrder_followsThePartOfTheDay() {
        XCTAssertEqual(DashboardLayout.order(for: .morning).first, .agenda)
        XCTAssertEqual(DashboardLayout.order(for: .afternoon).first, .tasks)
        XCTAssertEqual(DashboardLayout.order(for: .night).first, .wellness)
        for period in [DayPeriod.morning, .afternoon, .night] {
            XCTAssertEqual(Set(DashboardLayout.order(for: period)), Set(DashboardCard.allCases))
        }
    }

    func test_celebrationMessages_rotate_andCelebrateTheDay() {
        XCTAssertNotEqual(CelebrationMessages.message(number: 0, isDayComplete: false),
                          CelebrationMessages.message(number: 1, isDayComplete: false))
        XCTAssertEqual(CelebrationMessages.message(number: 5, isDayComplete: false),
                       CelebrationMessages.message(number: 0, isDayComplete: false))
        XCTAssertEqual(CelebrationMessages.message(number: 3, isDayComplete: true), CelebrationMessages.dayComplete)
    }
}
