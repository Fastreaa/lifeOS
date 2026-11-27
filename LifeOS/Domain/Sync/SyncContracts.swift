import Foundation

/// Cambios locales pendientes de subir.
nonisolated struct LocalChanges: Sendable {
    var projects: [Project] = []
    var tasks: [TaskItem] = []
    var profile: UserProfile?

    var count: Int { projects.count + tasks.count + (profile == nil ? 0 : 1) }
}

/// Cambios que llegan del servidor, con los cursores para la próxima bajada.
nonisolated struct RemoteChanges: Sendable {
    var projects: [Project] = []
    var tasks: [TaskItem] = []
    var profile: UserProfile?
    /// Último `server_updated_at` visto en cada tabla.
    var projectsCursor: String?
    var tasksCursor: String?
}

/// Progreso de sincronización de un usuario en este dispositivo.
nonisolated struct SyncState: Codable, Equatable, Sendable {
    /// Momento (reloj del iPhone) en que empezó la última subida correcta:
    /// lo modificado después se sube en la siguiente.
    var lastPushStartedAt: Date?
    /// Cursores del servidor: se pide lo que cambió después de ellos.
    var projectsCursor: String?
    var tasksCursor: String?
    var lastSyncedAt: Date?
}

nonisolated struct SyncReport: Equatable, Sendable {
    let pushed: Int
    let pulled: Int
    let finishedAt: Date
}

nonisolated enum SyncError: Error, Equatable, Sendable {
    case notSignedIn
}

/// Regla de conflictos v1: gana la última modificación (D-027).
nonisolated enum SyncMerge {
    /// Diferencias menores que esto se consideran iguales: Postgres guarda
    /// microsegundos y `Date`, más precisión.
    static let tolerance: TimeInterval = 0.001

    static func remoteWins(local: Date?, remote: Date) -> Bool {
        guard let local else { return true }
        return remote.timeIntervalSince(local) > tolerance
    }
}

/// Acceso al servidor. Solo `Infrastructure/Supabase` sabe que es Supabase.
@MainActor
protocol RemoteSyncGateway {
    func currentUserID() async -> UUID?
    /// Sube primero proyectos y después tareas (la base de datos exige que el
    /// proyecto de una tarea exista).
    func push(_ changes: LocalChanges, userID: UUID) async throws
    func pull(projectsSince: String?, tasksSince: String?) async throws -> RemoteChanges
}

/// Acceso a los datos locales para sincronizar, incluidos los borrados.
@MainActor
protocol LocalSyncStore {
    /// Todo lo modificado después de `date` (todo si es `nil`), borrados incluidos.
    func changes(since date: Date?) throws -> LocalChanges
    func project(withID id: UUID) throws -> Project?
    func task(withID id: UUID) throws -> TaskItem?
    func profile() throws -> UserProfile?
    func save(_ project: Project) throws
    func save(_ task: TaskItem) throws
    func save(_ profile: UserProfile) throws
}

/// Dónde se guarda `SyncState`, uno por usuario.
@MainActor
protocol SyncStateStore {
    func state(for userID: UUID) -> SyncState
    func save(_ state: SyncState, for userID: UUID)
}
