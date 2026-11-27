import Foundation
import Supabase

/// Sube y baja tareas, proyectos y perfil con PostgREST (D-027).
/// Traduce entre las entidades del dominio y las filas de Postgres.
nonisolated final class SupabaseSyncGateway: RemoteSyncGateway {
    /// Filas por página al bajar cambios.
    private static let pageSize = 500
    /// Máximo de páginas por sincronización; el resto llega en la siguiente.
    private static let maxPages = 10

    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    @MainActor
    func currentUserID() async -> UUID? {
        try? await client.auth.session.user.id
    }

    @MainActor
    func push(_ changes: LocalChanges, userID: UUID) async throws {
        if !changes.projects.isEmpty {
            let rows = changes.projects.map { ProjectPayload($0, userID: userID) }
            try await client.from("projects").upsert(rows, onConflict: "id").execute()
        }
        if !changes.tasks.isEmpty {
            let rows = changes.tasks.map { TaskPayload($0, userID: userID) }
            try await client.from("tasks").upsert(rows, onConflict: "id").execute()
        }
        if let profile = changes.profile {
            try await client.from("profiles")
                .upsert(ProfilePayload(profile, userID: userID), onConflict: "user_id")
                .execute()
        }
    }

    @MainActor
    func pull(projectsSince: String?, tasksSince: String?) async throws -> RemoteChanges {
        let projectRows: [ProjectRow] = try await fetchChanged("projects", since: projectsSince)
        let taskRows: [TaskRow] = try await fetchChanged("tasks", since: tasksSince)
        let profileRows: [ProfileRow] = try await client.from("profiles").select().execute().value

        var changes = RemoteChanges()
        // Una fila que no cumple las reglas del dominio se omite en lugar de
        // detener toda la sincronización.
        changes.projects = projectRows.compactMap { try? $0.toDomain() }
        changes.tasks = taskRows.compactMap { try? $0.toDomain() }
        changes.profile = profileRows.first.flatMap { try? $0.toDomain() }
        changes.projectsCursor = projectRows.last?.serverUpdatedAt
        changes.tasksCursor = taskRows.last?.serverUpdatedAt
        return changes
    }

    /// Filas con `server_updated_at` posterior al cursor, en orden, por páginas.
    @MainActor
    private func fetchChanged<Row: Decodable & Sendable & ServerStamped>(
        _ table: String,
        since cursor: String?
    ) async throws -> [Row] {
        var all: [Row] = []
        var current = cursor
        for _ in 0..<Self.maxPages {
            var query = client.from(table).select()
            if let current {
                query = query.gt("server_updated_at", value: current)
            }
            let page: [Row] = try await query
                .order("server_updated_at", ascending: true)
                .limit(Self.pageSize)
                .execute()
                .value
            all += page
            guard page.count == Self.pageSize, let last = page.last?.serverUpdatedAt else { break }
            current = last
        }
        return all
    }
}

// MARK: - Filas de Postgres

/// Filas que traen la marca de tiempo del servidor.
nonisolated protocol ServerStamped {
    var serverUpdatedAt: String { get }
}

/// Lo que se envía al subir. No incluye `server_updated_at`: lo pone Postgres.
nonisolated struct ProjectPayload: Encodable, Sendable {
    let id: UUID
    let userID: UUID
    let name: String
    let symbolName: String
    let color: String
    let createdAt: Date
    let updatedAt: Date
    let deletedAt: Date?

    init(_ project: Project, userID: UUID) {
        id = project.id
        self.userID = userID
        name = project.name
        symbolName = project.symbolName
        color = project.color.rawValue
        createdAt = project.createdAt
        updatedAt = project.updatedAt
        deletedAt = project.deletedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, color
        case userID = "user_id"
        case symbolName = "symbol_name"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

nonisolated struct ProjectRow: Decodable, Sendable, ServerStamped {
    let id: UUID
    let name: String
    let symbolName: String
    let color: String
    let createdAt: Date
    let updatedAt: Date
    let deletedAt: Date?
    let serverUpdatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, color
        case symbolName = "symbol_name"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
        case serverUpdatedAt = "server_updated_at"
    }

    func toDomain() throws -> Project {
        try Project(
            restoringID: id,
            name: name,
            symbolName: symbolName,
            color: ProjectColor(rawValue: color) ?? .gray,
            createdAt: createdAt,
            updatedAt: updatedAt,
            deletedAt: deletedAt
        )
    }
}

nonisolated struct TaskPayload: Encodable, Sendable {
    let id: UUID
    let userID: UUID
    let projectID: UUID?
    let title: String
    let notes: String?
    let priority: Int
    let dueDate: Date?
    let estimatedMinutes: Int?
    let completedAt: Date?
    let createdAt: Date
    let updatedAt: Date
    let deletedAt: Date?

    init(_ task: TaskItem, userID: UUID) {
        id = task.id
        self.userID = userID
        projectID = task.projectID
        title = task.title
        notes = task.notes
        priority = task.priority.rawValue
        dueDate = task.dueDate
        estimatedMinutes = task.estimatedMinutes
        completedAt = task.completedAt
        createdAt = task.createdAt
        updatedAt = task.updatedAt
        deletedAt = task.deletedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, notes, priority
        case userID = "user_id"
        case projectID = "project_id"
        case dueDate = "due_date"
        case estimatedMinutes = "estimated_minutes"
        case completedAt = "completed_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

nonisolated struct TaskRow: Decodable, Sendable, ServerStamped {
    let id: UUID
    let projectID: UUID?
    let title: String
    let notes: String?
    let priority: Int
    let dueDate: Date?
    let estimatedMinutes: Int?
    let completedAt: Date?
    let createdAt: Date
    let updatedAt: Date
    let deletedAt: Date?
    let serverUpdatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, notes, priority
        case projectID = "project_id"
        case dueDate = "due_date"
        case estimatedMinutes = "estimated_minutes"
        case completedAt = "completed_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
        case serverUpdatedAt = "server_updated_at"
    }

    func toDomain() throws -> TaskItem {
        guard let priority = TaskPriority(rawValue: priority) else {
            throw TaskRecordError.invalidPriority(priority)
        }
        return try TaskItem(
            restoringID: id,
            title: title,
            notes: notes,
            priority: priority,
            dueDate: dueDate,
            estimatedMinutes: estimatedMinutes,
            completedAt: completedAt,
            createdAt: createdAt,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
            projectID: projectID
        )
    }
}

nonisolated struct ProfilePayload: Encodable, Sendable {
    let userID: UUID
    let displayName: String?
    let dayStartMinute: Int
    let dayEndMinute: Int
    let hasCompletedOnboarding: Bool
    let createdAt: Date
    let updatedAt: Date

    init(_ profile: UserProfile, userID: UUID) {
        self.userID = userID
        displayName = profile.displayName
        dayStartMinute = profile.dayStartMinute
        dayEndMinute = profile.dayEndMinute
        hasCompletedOnboarding = profile.hasCompletedOnboarding
        createdAt = profile.createdAt
        updatedAt = profile.updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
        case dayStartMinute = "day_start_minute"
        case dayEndMinute = "day_end_minute"
        case hasCompletedOnboarding = "has_completed_onboarding"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

nonisolated struct ProfileRow: Decodable, Sendable {
    let displayName: String?
    let dayStartMinute: Int
    let dayEndMinute: Int
    let hasCompletedOnboarding: Bool
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case dayStartMinute = "day_start_minute"
        case dayEndMinute = "day_end_minute"
        case hasCompletedOnboarding = "has_completed_onboarding"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    /// El id local lo pone `SyncEngine` al fusionar; aquí uno provisional.
    func toDomain() throws -> UserProfile {
        try UserProfile(
            restoringID: UUID(),
            displayName: displayName,
            dayStartMinute: dayStartMinute,
            dayEndMinute: dayEndMinute,
            hasCompletedOnboarding: hasCompletedOnboarding,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
