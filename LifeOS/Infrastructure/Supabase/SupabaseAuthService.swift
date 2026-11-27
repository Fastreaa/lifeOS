import Foundation
import Supabase

/// Inicio de sesión con correo y contraseña usando el SDK de Supabase.
/// El SDK guarda la sesión en el Llavero y renueva los tokens solo.
/// LifeOS nunca guarda la contraseña: solo la envía a Supabase.
nonisolated final class SupabaseAuthService: AuthService {
    private let client: SupabaseClient

    /// Comparte el cliente con la sincronización (una sola sesión).
    init(client: SupabaseClient) {
        self.client = client
    }

    @MainActor
    var isConfigured: Bool { true }

    @MainActor
    func currentUser() async -> AuthUser? {
        guard let session = try? await client.auth.session else { return nil }
        return AuthUser(id: session.user.id, email: session.user.email)
    }

    @MainActor
    func signUp(email: String, password: String) async throws -> AuthUser {
        let response = try await client.auth.signUp(email: email, password: password)
        // Sin sesión significa que Supabase espera una confirmación por correo.
        guard response.session != nil else {
            throw AuthServiceError.emailConfirmationRequired
        }
        return AuthUser(id: response.user.id, email: response.user.email)
    }

    @MainActor
    func signIn(email: String, password: String) async throws -> AuthUser {
        let session = try await client.auth.signIn(email: email, password: password)
        return AuthUser(id: session.user.id, email: session.user.email)
    }

    @MainActor
    func signOut() async throws {
        try await client.auth.signOut()
    }
}
