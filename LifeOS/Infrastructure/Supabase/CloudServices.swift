import Foundation
import Supabase

/// Servicios de la nube. Un solo `SupabaseClient` compartido por la
/// autenticación y la sincronización, para que usen la misma sesión.
struct CloudServices {
    let auth: any AuthService
    /// `nil` si no hay configuración: modo solo local.
    let syncGateway: (any RemoteSyncGateway)?
    let assistant: any AssistantService

    /// Servicios reales si hay configuración válida; si no, modo solo local.
    @MainActor
    static func make(usesCloud: Bool) -> CloudServices {
        guard usesCloud, let configuration = SupabaseConfiguration.load() else {
            return CloudServices(
                auth: UnconfiguredAuthService(),
                syncGateway: nil,
                assistant: UnconfiguredAssistantService()
            )
        }
        let client = SupabaseClient(supabaseURL: configuration.url, supabaseKey: configuration.key)
        return CloudServices(
            auth: SupabaseAuthService(client: client),
            syncGateway: SupabaseSyncGateway(client: client),
            assistant: SupabaseAssistantService(client: client)
        )
    }
}
