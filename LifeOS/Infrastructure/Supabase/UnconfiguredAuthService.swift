import Foundation

/// Servicio para cuando no hay configuración de Supabase (o en pruebas de
/// interfaz): la app funciona solo en local y no se puede iniciar sesión.
nonisolated final class UnconfiguredAuthService: AuthService {
    @MainActor
    var isConfigured: Bool { false }

    @MainActor
    func currentUser() async -> AuthUser? { nil }

    @MainActor
    func signUp(email: String, password: String) async throws -> AuthUser {
        throw AuthServiceError.notConfigured
    }

    @MainActor
    func signIn(email: String, password: String) async throws -> AuthUser {
        throw AuthServiceError.notConfigured
    }

    @MainActor
    func signOut() async throws {}
}
