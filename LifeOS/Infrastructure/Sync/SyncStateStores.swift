import Foundation

/// Guarda el progreso de sincronización en `UserDefaults`, uno por usuario.
/// Si no se puede leer, se empieza de cero (se vuelve a subir todo, sin
/// duplicar: el servidor identifica cada registro por su id).
nonisolated final class UserDefaultsSyncStateStore: SyncStateStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    @MainActor
    func state(for userID: UUID) -> SyncState {
        guard let data = defaults.data(forKey: key(for: userID)),
              let state = try? JSONDecoder().decode(SyncState.self, from: data) else {
            return SyncState()
        }
        return state
    }

    @MainActor
    func save(_ state: SyncState, for userID: UUID) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: key(for: userID))
    }

    private func key(for userID: UUID) -> String {
        "lifeos.sync.\(userID.uuidString)"
    }
}

/// Progreso de sincronización solo en memoria. Para pruebas.
nonisolated final class InMemorySyncStateStore: SyncStateStore {
    private var states: [UUID: SyncState] = [:]

    @MainActor
    func state(for userID: UUID) -> SyncState {
        states[userID] ?? SyncState()
    }

    @MainActor
    func save(_ state: SyncState, for userID: UUID) {
        states[userID] = state
    }
}
