import XCTest
@testable import LifeOS

@MainActor
final class SyncViewModelTests: XCTestCase {
    private func makeEngine(remote: FakeRemoteGateway) throws -> (SyncEngine, AppDependencies) {
        let dependencies = try AppDependencies(inMemory: true)
        let engine = SyncEngine(
            local: SwiftDataSyncStore(container: dependencies.modelContainer),
            remote: remote,
            stateStore: InMemorySyncStateStore()
        )
        return (engine, dependencies)
    }

    func test_withoutEngine_isUnavailable() async {
        let viewModel = SyncViewModel(engine: nil)

        await viewModel.syncNow()

        XCTAssertEqual(viewModel.status, .unavailable)
        XCTAssertFalse(viewModel.isAvailable)
    }

    func test_signedOut_staysIdle() async throws {
        let (engine, _) = try makeEngine(remote: FakeRemoteGateway(userID: nil))
        let viewModel = SyncViewModel(engine: engine)

        await viewModel.syncNow()

        XCTAssertEqual(viewModel.status, .idle)
    }

    func test_success_reloadsOnlyWhenSomethingArrived() async throws {
        let remote = FakeRemoteGateway()
        let (engine, _) = try makeEngine(remote: remote)
        var reloads = 0
        let viewModel = SyncViewModel(engine: engine) { reloads += 1 }

        await viewModel.syncNow()
        XCTAssertEqual(reloads, 0)
        if case .synced = viewModel.status {} else { XCTFail("Debería estar sincronizado") }

        remote.store(task: try TaskItem(title: "Desde otro dispositivo"))
        await viewModel.syncNow()
        XCTAssertEqual(reloads, 1)
    }

    func test_failure_showsMessage() async throws {
        let remote = FakeRemoteGateway()
        remote.failsPush = true
        let (engine, dependencies) = try makeEngine(remote: remote)
        try dependencies.taskRepository.save(try TaskItem(title: "Pendiente de subir"))
        let viewModel = SyncViewModel(engine: engine)

        await viewModel.syncNow()

        if case .failed = viewModel.status {} else { XCTFail("Debería mostrar el fallo") }
    }
}
