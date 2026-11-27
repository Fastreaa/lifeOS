import XCTest
@testable import LifeOS

@MainActor
final class AgendaAddBlocksTests: XCTestCase {
    func test_addBlocks_savesAndRefreshesToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repository = try AppDependencies(inMemory: true).timeBlockRepository
        let viewModel = AgendaViewModel(repository: repository, calendar: calendar) { now }
        viewModel.load()
        let today = LocalDay(now, calendar: calendar)

        try viewModel.addBlocks([
            try TimeBlock(day: today, title: "Ensayo", kind: .study, startMinute: 720, endMinute: 780),
            try TimeBlock(day: today, title: "Descanso", kind: .rest, startMinute: 780, endMinute: 795)
        ])

        XCTAssertEqual(viewModel.todayBlocks.map(\.title), ["Ensayo", "Descanso"])
        XCTAssertEqual(try repository.fetchBlocks(on: today).count, 2)
    }
}
