import XCTest
@testable import LifeOS

@MainActor
final class ChoppaTests: XCTestCase {
    private let screen = CGSize(width: 390, height: 760)
    private let avatar: CGFloat = 60

    func test_corners_stayClearOfBarsAndInsideTheScreen() {
        for corner in SpiritCorner.allCases {
            let point = corner.point(in: screen, avatarSize: avatar)

            XCTAssertGreaterThanOrEqual(point.x - avatar / 2, SpiritCorner.sideMargin)
            XCTAssertLessThanOrEqual(point.x + avatar / 2, screen.width - SpiritCorner.sideMargin)
            XCTAssertGreaterThanOrEqual(point.y - avatar / 2, SpiritCorner.topClearance)
            XCTAssertLessThanOrEqual(point.y + avatar / 2, screen.height - SpiritCorner.bottomClearance)
        }
    }

    func test_nearestCorner_followsWhereItWasDropped() {
        XCTAssertEqual(SpiritCorner.nearest(to: CGPoint(x: 20, y: 120), in: screen, avatarSize: avatar), .topLeading)
        XCTAssertEqual(SpiritCorner.nearest(to: CGPoint(x: 380, y: 140), in: screen, avatarSize: avatar), .topTrailing)
        XCTAssertEqual(SpiritCorner.nearest(to: CGPoint(x: 30, y: 700), in: screen, avatarSize: avatar), .bottomLeading)
        XCTAssertEqual(SpiritCorner.nearest(to: CGPoint(x: 300, y: 600), in: screen, avatarSize: avatar), .bottomTrailing)
    }

    func test_tinyScreen_neverProducesInvertedCorners() {
        let tiny = CGSize(width: 50, height: 100)

        let top = SpiritCorner.topTrailing.point(in: tiny, avatarSize: avatar)
        let bottom = SpiritCorner.bottomLeading.point(in: tiny, avatarSize: avatar)

        XCTAssertGreaterThanOrEqual(bottom.y, top.y)
        XCTAssertGreaterThanOrEqual(top.x, SpiritCorner.bottomLeading.point(in: tiny, avatarSize: avatar).x)
    }

    func test_mood_followsTheAssistant() async throws {
        let name = "lifeos.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        let viewModel = AssistantViewModel(service: FakeAssistantService(), defaults: defaults) { _ in
            AssistantContextBuilder.make(
                pendingTasks: [], todayBlocks: [], dayWindow: DayPlan.defaultWindow, habitsToday: [],
                wellnessToday: nil, includeWellness: false, now: .now, calendar: .current
            )
        }

        XCTAssertEqual(viewModel.spiritMood(hour: 12), .calm)
        XCTAssertEqual(viewModel.spiritMood(hour: 23), .sleepy)
        XCTAssertEqual(viewModel.spiritMood(hour: 3), .sleepy)

        await viewModel.requestSummary()

        XCTAssertEqual(viewModel.spiritMood(hour: 12), .happy)
        XCTAssertEqual(viewModel.spiritMood(hour: 23), .happy)
    }
}
