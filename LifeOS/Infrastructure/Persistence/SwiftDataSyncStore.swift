import Foundation
import SwiftData

/// Acceso a SwiftData para la sincronización. A diferencia de los
/// repositorios, incluye los registros borrados (el borrado también se sube).
nonisolated final class SwiftDataSyncStore: LocalSyncStore {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    @MainActor
    private var context: ModelContext { container.mainContext }

    @MainActor
    func changes(since date: Date?) throws -> LocalChanges {
        var changes = LocalChanges()
        if let date {
            changes.projects = try context.fetch(
                FetchDescriptor<ProjectRecord>(predicate: #Predicate { $0.updatedAt > date })
            ).map { try $0.toDomain() }
            changes.tasks = try context.fetch(
                FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.updatedAt > date })
            ).map { try $0.toDomain() }
        } else {
            changes.projects = try context.fetch(FetchDescriptor<ProjectRecord>()).map { try $0.toDomain() }
            changes.tasks = try context.fetch(FetchDescriptor<TaskRecord>()).map { try $0.toDomain() }
        }
        if let profile = try profile(), date.map({ profile.updatedAt > $0 }) ?? true {
            changes.profile = profile
        }
        return changes
    }

    @MainActor
    func project(withID id: UUID) throws -> Project? {
        try projectRecord(withID: id)?.toDomain()
    }

    @MainActor
    func task(withID id: UUID) throws -> TaskItem? {
        try taskRecord(withID: id)?.toDomain()
    }

    @MainActor
    func profile() throws -> UserProfile? {
        var descriptor = FetchDescriptor<UserProfileRecord>(sortBy: [SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first?.toDomain()
    }

    @MainActor
    func save(_ project: Project) throws {
        if let existing = try projectRecord(withID: project.id) {
            existing.apply(project)
        } else {
            context.insert(ProjectRecord(from: project))
        }
        try context.save()
    }

    @MainActor
    func save(_ task: TaskItem) throws {
        if let existing = try taskRecord(withID: task.id) {
            existing.apply(task)
        } else {
            context.insert(TaskRecord(from: task))
        }
        try context.save()
    }

    @MainActor
    func save(_ profile: UserProfile) throws {
        var descriptor = FetchDescriptor<UserProfileRecord>(sortBy: [SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            existing.apply(profile)
        } else {
            context.insert(UserProfileRecord(from: profile))
        }
        try context.save()
    }

    @MainActor
    private func projectRecord(withID id: UUID) throws -> ProjectRecord? {
        var descriptor = FetchDescriptor<ProjectRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    @MainActor
    private func taskRecord(withID id: UUID) throws -> TaskRecord? {
        var descriptor = FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
