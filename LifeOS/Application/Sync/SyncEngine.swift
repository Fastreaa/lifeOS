import Foundation

/// Coordina una sincronización completa: subir lo local, bajar lo remoto y
/// fusionar con la regla "gana la última modificación" (D-027).
///
/// No sabe nada de Supabase ni de SwiftData: trabaja con protocolos, por eso
/// se prueba entero con un servidor falso.
final class SyncEngine {
    private let local: any LocalSyncStore
    private let remote: any RemoteSyncGateway
    private let stateStore: any SyncStateStore
    private let now: () -> Date

    init(
        local: any LocalSyncStore,
        remote: any RemoteSyncGateway,
        stateStore: any SyncStateStore,
        now: @escaping () -> Date = { Date() }
    ) {
        self.local = local
        self.remote = remote
        self.stateStore = stateStore
        self.now = now
    }

    /// Ver D-013.
    nonisolated deinit {}

    func sync() async throws -> SyncReport {
        guard let userID = await remote.currentUserID() else {
            throw SyncError.notSignedIn
        }
        var state = stateStore.state(for: userID)

        // 1. Subir. La marca se toma ANTES de leer: lo que cambie durante la
        //    subida tendrá una fecha posterior y se subirá la próxima vez.
        let pushStartedAt = now()
        let pending = try local.changes(since: state.lastPushStartedAt)
        if pending.count > 0 {
            try await remote.push(pending, userID: userID)
        }
        state.lastPushStartedAt = pushStartedAt
        stateStore.save(state, for: userID)

        // 2. Bajar y fusionar.
        let incoming = try await remote.pull(
            projectsSince: state.projectsCursor,
            tasksSince: state.tasksCursor
        )
        let applied = try apply(incoming)

        state.projectsCursor = incoming.projectsCursor ?? state.projectsCursor
        state.tasksCursor = incoming.tasksCursor ?? state.tasksCursor
        let finishedAt = now()
        state.lastSyncedAt = finishedAt
        stateStore.save(state, for: userID)

        return SyncReport(pushed: pending.count, pulled: applied, finishedAt: finishedAt)
    }

    /// Aplica solo lo que es más reciente que la copia local. Lo que acabamos
    /// de subir vuelve en la bajada con la misma fecha y no se aplica.
    private func apply(_ incoming: RemoteChanges) throws -> Int {
        var applied = 0

        for project in incoming.projects {
            let current = try local.project(withID: project.id)
            if SyncMerge.remoteWins(local: current?.updatedAt, remote: project.updatedAt) {
                try local.save(project)
                applied += 1
            }
        }

        for task in incoming.tasks {
            let current = try local.task(withID: task.id)
            if SyncMerge.remoteWins(local: current?.updatedAt, remote: task.updatedAt) {
                try local.save(task)
                applied += 1
            }
        }

        if let remoteProfile = incoming.profile {
            let localProfile = try local.profile()
            if SyncMerge.remoteWins(local: localProfile?.updatedAt, remote: remoteProfile.updatedAt) {
                // El perfil local conserva su id; los datos vienen del servidor.
                let merged = try UserProfile(
                    restoringID: localProfile?.id ?? remoteProfile.id,
                    displayName: remoteProfile.displayName,
                    dayStartMinute: remoteProfile.dayStartMinute,
                    dayEndMinute: remoteProfile.dayEndMinute,
                    hasCompletedOnboarding: remoteProfile.hasCompletedOnboarding,
                    createdAt: localProfile?.createdAt ?? remoteProfile.createdAt,
                    updatedAt: remoteProfile.updatedAt
                )
                try local.save(merged)
                applied += 1
            }
        }

        return applied
    }
}
