import Foundation
import Observation

/// Estado de la sincronización para la interfaz, y el botón "Sincronizar ahora".
@Observable
final class SyncViewModel {
    enum Status: Equatable {
        /// Sin configuración de Supabase: solo local.
        case unavailable
        /// Configurado, pero sin sesión o aún sin sincronizar.
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    private(set) var status: Status

    private let engine: SyncEngine?
    /// Se llama cuando la sincronización trajo cambios, para recargar las vistas.
    private let onDataChanged: () -> Void

    init(engine: SyncEngine?, onDataChanged: @escaping () -> Void = {}) {
        self.engine = engine
        self.onDataChanged = onDataChanged
        self.status = engine == nil ? .unavailable : .idle
    }

    /// Ver D-013.
    nonisolated deinit {}

    var isAvailable: Bool { engine != nil }
    var isSyncing: Bool { status == .syncing }

    func syncNow() async {
        guard let engine else {
            status = .unavailable
            return
        }
        // Una sola sincronización a la vez.
        guard !isSyncing else { return }
        status = .syncing
        do {
            let report = try await engine.sync()
            if report.pulled > 0 {
                onDataChanged()
            }
            status = .synced(report.finishedAt)
        } catch SyncError.notSignedIn {
            status = .idle
        } catch {
            status = .failed(String(localized: "No se pudo sincronizar. Revisa tu conexión; tus datos siguen guardados en el iPhone."))
        }
    }
}
