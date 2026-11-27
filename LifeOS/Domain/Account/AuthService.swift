import Foundation

/// Usuario con sesión iniciada.
nonisolated struct AuthUser: Equatable, Sendable {
    let id: UUID
    let email: String?
}

/// Errores de autenticación que la app sabe explicar.
nonisolated enum AuthServiceError: Error, Equatable, Sendable {
    /// Supabase pide confirmar el correo: el interruptor "Confirm email" está
    /// activado y LifeOS no envía correos (ver D-026).
    case emailConfirmationRequired
    /// No hay configuración de Supabase: modo solo local.
    case notConfigured
}

/// Contrato para iniciar sesión con correo y contraseña. Solo
/// `Infrastructure/` sabe que detrás está Supabase (D-023, D-026).
@MainActor
protocol AuthService {
    /// `false` si la app no tiene configuración de Supabase: modo solo local.
    var isConfigured: Bool { get }

    /// El usuario con sesión guardada, o `nil`.
    func currentUser() async -> AuthUser?

    /// Crea una cuenta y abre la sesión.
    func signUp(email: String, password: String) async throws -> AuthUser

    /// Abre la sesión de una cuenta existente.
    func signIn(email: String, password: String) async throws -> AuthUser

    func signOut() async throws
}
