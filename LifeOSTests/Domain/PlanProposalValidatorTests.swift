import XCTest
@testable import LifeOS

@MainActor
final class PlanProposalValidatorTests: XCTestCase {
    private let day = LocalDay(year: 2027, month: 1, day: 15)
    private let window = 420...1380 // 07:00–23:00
    private let nowMinute = 480     // 08:00

    private func tasks() throws -> [String: TaskItem] {
        ["t1": try TaskItem(title: "Ensayo"), "t2": try TaskItem(title: "Leer")]
    }

    private func classBlock() throws -> TimeBlock {
        try TimeBlock(day: day, title: "Clase", kind: .classSession, startMinute: 540, endMinute: 660)
    }

    private func task(_ ref: String?, _ start: Int, _ end: Int, kind: BlockKind? = nil) -> PlanProposal {
        PlanProposal(type: .task, ref: ref, kind: kind, startMinute: start, endMinute: end, reason: "")
    }

    private func review(_ proposals: [PlanProposal]) throws -> [ReviewedProposal] {
        PlanProposalValidator.review(proposals, tasksByRef: try tasks(), blocks: [try classBlock()],
                                     window: window, nowMinute: nowMinute)
    }

    func test_validTask_usesTaskTitleAndDefaultKind() throws {
        let item = try XCTUnwrap(try review([task("t1", 720, 780)]).first)

        XCTAssertNil(item.issue)
        XCTAssertEqual(item.title, "Ensayo")
        XCTAssertEqual(item.kind, .study)
    }

    func test_rest_isTitledDescanso() throws {
        let rest = PlanProposal(type: .rest, ref: nil, kind: nil, startMinute: 700, endMinute: 715, reason: "Pausa")

        let item = try XCTUnwrap(try review([rest]).first)

        XCTAssertNil(item.issue)
        XCTAssertEqual(item.kind, .rest)
        XCTAssertEqual(item.title, "Descanso")
    }

    func test_kind_onlyAllowsTaskKinds() throws {
        let items = try review([task("t1", 720, 780, kind: .exercise), task("t2", 800, 860, kind: .classSession)])

        XCTAssertEqual(items[0].kind, .exercise)
        XCTAssertEqual(items[1].kind, .study)
    }

    func test_timingRules() throws {
        let items = try review([
            task("t1", 1380, 1440),  // después de tu horario
            task("t1", 450, 470),    // antes de ahora
            task("t1", 600, 700),    // se cruza con la clase
            task("t1", 800, 802)     // menos de 5 minutos
        ])

        XCTAssertEqual(items.map(\.issue), [.outsideDay, .inPast, .overlapsBlock("Clase"), .invalidTime])
    }

    func test_proposals_cannotOverlapEachOther_butMayTouch() throws {
        let items = try review([task("t1", 720, 780), task("t2", 750, 810), task("t2", 780, 840)])

        XCTAssertEqual(items.map(\.issue), [nil, .overlapsProposal, nil])
    }

    func test_unknownAndDuplicateTasks() throws {
        let items = try review([task("t9", 700, 720), task("t1", 720, 780), task("t1", 800, 860)])

        XCTAssertEqual(items.map(\.issue), [.unknownTask, nil, .duplicateTask])
    }

    func test_invalidFirstAttempt_doesNotBlockALaterValidOne() throws {
        let items = try review([task("t1", 450, 470), task("t1", 720, 780)])

        XCTAssertEqual(items.map(\.issue), [.inPast, nil])
    }

    func test_longTaskTitles_fitInABlock() throws {
        let long = String(repeating: "a", count: 150)
        let items = PlanProposalValidator.review(
            [task("t1", 720, 780)], tasksByRef: ["t1": try TaskItem(title: long)],
            blocks: [], window: window, nowMinute: nowMinute
        )

        XCTAssertEqual(items[0].title.count, TimeBlock.maxTitleLength)
        XCTAssertNoThrow(try TimeBlock(day: day, title: items[0].title, kind: .study, startMinute: 720, endMinute: 780))
    }
}
