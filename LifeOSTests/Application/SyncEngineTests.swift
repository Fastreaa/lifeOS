import XCTest
@testable import LifeOS

/// Servidor falso en memoria: numera cada escritura como haría
/// `server_updated_at` y responde a las bajadas por cursor.
nonisolated final class FakeRemoteGateway: RemoteSyncGateway {
    var userID: UUID?
    var failsPush = false
    private var counter = 0
    private(set) var serverTasks: [UUID: (task: TaskItem, stamp: Int)] = [:]
    private(set) var serverProjects: [UUID: (project: Project, stamp: Int)] = [:]
    private(set) var serverProfile: UserProfile?
    private(set) var pushCalls: [LocalChanges] = []

    init(userID: UUID? = UUID()) {
        self.userID = userID
    }

    @MainActor func currentUserID() async -> UUID? { userID }

    @MainActor func push(_ changes: LocalChanges, userID: UUID) async throws {
        if failsPush { throw URLError(.notConnectedToInternet) }
        pushCalls.append(changes)
        changes.projects.forEach { store(project: $0) }
        changes.tasks.forEach { store(task: $0) }
        if let profile = changes.profile { serverProfile = profile }
    }

    @MainActor func pull(projectsSince: String?, tasksSince: String?) async throws -> RemoteChanges {
        let projectsAfter = projectsSince.flatMap { Int($0) } ?? 0
        let tasksAfter = tasksSince.flatMap { Int($0) } ?? 0
        let projects = serverProjects.values.filter { $0.stamp > projectsAfter }.sorted { $0.stamp < $1.stamp }
        let tasks = serverTasks.values.filter { $0.stamp > tasksAfter }.sorted { $0.stamp < $1.stamp }
        var changes = RemoteChanges()
        changes.projects = projects.map(\.project)
        changes.tasks = tasks.map(\.task)
        changes.profile = serverProfile
        changes.projectsCursor = projects.last.map { String($0.stamp) }
        changes.tasksCursor = tasks.last.map { String($0.stamp) }
        return changes
    }

    /// También sirve para simular un cambio hecho desde otro dispositivo.
    @MainActor func store(task: TaskItem) {
        counter += 1
        serverTasks[task.id] = (task, counter)
    }

    @MainActor func store(project: Project) {
        counter += 1
        serverProjects[project.id] = (project, counter)
    }
}

@MainActor
final class SyncEngineTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    private struct SUT {
        let engine: SyncEngine
        let remote: FakeRemoteGateway
        let dependencies: AppDependencies
    }

    private func makeSUT(remote: FakeRemoteGateway = FakeRemoteGateway()) throws -> SUT {
        let dependencies = try AppDependencies(inMemory: true)
        let engine = SyncEngine(
            local: SwiftDataSyncStore(container: dependencies.modelContainer),
            remote: remote,
            stateStore: InMemorySyncStateStore()
        ) { [unowned self] in self.clock }
        return SUT(engine: engine, remote: remote, dependencies: dependencies)
    }

    /// Crea un proyecto, una tarea de ese proyecto y un perfil locales.
    @discardableResult
    private func seedLocalData(_ sut: SUT) throws -> (Project, TaskItem) {
        let project = try Project(name: "Universidad", now: clock.addingTimeInterval(-60))
        try sut.dependencies.projectRepository.save(project)
        let task = try TaskItem(title: "Ensayo", projectID: project.id, now: clock.addingTimeInterval(-60))
        try sut.dependencies.taskRepository.save(task)
        try sut.dependencies.profileRepository.save(.makeDefault(now: clock.addingTimeInterval(-60)))
        return (project, task)
    }

    func test_sync_whenSignedOut_throws() async throws {
        let sut = try makeSUT(remote: FakeRemoteGateway(userID: nil))

        do {
            _ = try await sut.engine.sync()
            XCTFail("Debería fallar sin sesión")
        } catch {
            XCTAssertEqual(error as? SyncError, .notSignedIn)
        }
    }

    func test_firstSync_pushesEverything_andPullsNothingNew() async throws {
        let sut = try makeSUT()
        let (project, task) = try seedLocalData(sut)

        let report = try await sut.engine.sync()

        XCTAssertEqual(report.pushed, 3)
        XCTAssertEqual(report.pulled, 0, "Lo que acabamos de subir no debe aplicarse de nuevo")
        XCTAssertEqual(sut.remote.serverProjects[project.id]?.project, project)
        XCTAssertEqual(sut.remote.serverTasks[task.id]?.task, task)
        XCTAssertNotNil(sut.remote.serverProfile)
    }

    func test_secondSync_withoutChanges_pushesNothing() async throws {
        let sut = try makeSUT()
        try seedLocalData(sut)
        _ = try await sut.engine.sync()

        clock = clock.addingTimeInterval(60)
        let report = try await sut.engine.sync()

        XCTAssertEqual(report.pushed, 0)
        XCTAssertEqual(sut.remote.pushCalls.count, 1)
    }

    func test_localEdit_isPushedNextTime() async throws {
        let sut = try makeSUT()
        var (_, task) = try seedLocalData(sut)
        _ = try await sut.engine.sync()

        try task.update(title: "Ensayo final", notes: nil, priority: .high,
                        dueDate: nil, estimatedMinutes: nil, now: clock.addingTimeInterval(30))
        try sut.dependencies.taskRepository.save(task)
        clock = clock.addingTimeInterval(60)
        let report = try await sut.engine.sync()

        XCTAssertEqual(report.pushed, 1)
        XCTAssertEqual(sut.remote.serverTasks[task.id]?.task.title, "Ensayo final")
    }

    func test_newerRemoteChange_isApplied() async throws {
        let sut = try makeSUT()
        var (_, task) = try seedLocalData(sut)
        _ = try await sut.engine.sync()

        try task.update(title: "Cambiado en otro dispositivo", notes: nil, priority: .low,
                        dueDate: nil, estimatedMinutes: nil, now: clock.addingTimeInterval(300))
        sut.remote.store(task: task)
        let report = try await sut.engine.sync()

        XCTAssertEqual(report.pulled, 1)
        XCTAssertEqual(try sut.dependencies.taskRepository.task(withID: task.id)?.title, "Cambiado en otro dispositivo")
    }

    func test_olderRemoteChange_doesNotOverwriteLocal() async throws {
        let sut = try makeSUT()
        var (_, task) = try seedLocalData(sut)
        _ = try await sut.engine.sync()
        let original = task

        try task.update(title: "Versión local nueva", notes: nil, priority: .medium,
                        dueDate: nil, estimatedMinutes: nil, now: clock.addingTimeInterval(30))
        try sut.dependencies.taskRepository.save(task)
        var stale = original
        try stale.update(title: "Versión remota vieja", notes: nil, priority: .medium,
                         dueDate: nil, estimatedMinutes: nil, now: clock.addingTimeInterval(10))
        sut.remote.store(task: stale)
        clock = clock.addingTimeInterval(60)
        _ = try await sut.engine.sync()

        XCTAssertEqual(try sut.dependencies.taskRepository.task(withID: task.id)?.title, "Versión local nueva")
        XCTAssertEqual(sut.remote.serverTasks[task.id]?.task.title, "Versión local nueva")
    }

    func test_deletion_isPushed() async throws {
        let sut = try makeSUT()
        var (_, task) = try seedLocalData(sut)
        _ = try await sut.engine.sync()

        task.markDeleted(at: clock.addingTimeInterval(30))
        try sut.dependencies.taskRepository.save(task)
        clock = clock.addingTimeInterval(60)
        _ = try await sut.engine.sync()

        XCTAssertEqual(sut.remote.serverTasks[task.id]?.task.isDeleted, true)
    }

    func test_otherAccount_startsFromScratch() async throws {
        let remote = FakeRemoteGateway()
        let sut = try makeSUT(remote: remote)
        try seedLocalData(sut)
        _ = try await sut.engine.sync()

        remote.userID = UUID()
        let report = try await sut.engine.sync()

        XCTAssertEqual(report.pushed, 3)
    }

    func test_failedPush_keepsChangesPending() async throws {
        let remote = FakeRemoteGateway()
        let sut = try makeSUT(remote: remote)
        try seedLocalData(sut)

        remote.failsPush = true
        do {
            _ = try await sut.engine.sync()
            XCTFail("La subida debería fallar")
        } catch {}

        remote.failsPush = false
        let report = try await sut.engine.sync()
        XCTAssertEqual(report.pushed, 3)
    }

    func test_merge_rule() {
        let base = Date(timeIntervalSince1970: 1_000)

        XCTAssertTrue(SyncMerge.remoteWins(local: nil, remote: base))
        XCTAssertTrue(SyncMerge.remoteWins(local: base, remote: base.addingTimeInterval(1)))
        XCTAssertFalse(SyncMerge.remoteWins(local: base, remote: base.addingTimeInterval(0.0005)))
        XCTAssertFalse(SyncMerge.remoteWins(local: base, remote: base.addingTimeInterval(-1)))
    }
}
