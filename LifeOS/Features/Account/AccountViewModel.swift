import Foundation
import Observation

/// Cuenta con correo y contraseña: estado, validación y acciones.
@Observable
final class AccountViewModel {
    enum Phase: Equatable {
        /// Sin configuración de Supabase: solo local.
        case unavailable
        case signedOut
        case signedIn(email: String)
    }

    enum Mode: Equatable {
        case signIn
        case signUp
    }

    /// Longitud mínima al crear una contraseña.
    static let minimumPasswordLength = 8

    private(set) var phase: Phase
    var mode: Mode = .signIn
    var email = ""
    var password = ""
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    private let service: any AuthService

    init(service: any AuthService) {
        self.service = service
        self.phase = service.isConfigured ? .signedOut : .unavailable
    }

    /// Ver D-013.
    nonisolated deinit {}

    var canSubmit: Bool {
        guard !isWorking, Self.isValidEmail(email) else { return false }
        switch mode {
        case .signIn: return !password.isEmpty
        case .signUp: return password.count >= Self.minimumPasswordLength
        }
    }

    // MARK: - Acciones

    func load() async {
        guard service.isConfigured else {
            phase = .unavailable
            return
        }
        if let user = await service.currentUser() {
            phase = .signedIn(email: user.email ?? "")
        } else {
            phase = .signedOut
        }
    }

    /// Crea la cuenta o inicia sesión, según el modo elegido.
    func submit() async {
        let address = Self.normalizedEmail(email)
        guard Self.isValidEmail(address) else {
            errorMessage = String(localized: "Escribe un correo válido.")
            return
        }
        if mode == .signUp && password.count < Self.minimumPasswordLength {
            errorMessage = String(localized: "La contraseña debe tener al menos \(Self.minimumPasswordLength) caracteres.")
            return
        }

        isWorking = true
        defer { isWorking = false }
        do {
            let user = switch mode {
            case .signIn: try await service.signIn(email: address, password: password)
            case .signUp: try await service.signUp(email: address, password: password)
            }
            password = ""
            errorMessage = nil
            phase = .signedIn(email: user.email ?? address)
        } catch AuthServiceError.emailConfirmationRequired {
            errorMessage = String(localized: "Supabase está pidiendo confirmar el correo. Desactiva «Confirm email» en Authentication → Sign In / Providers → Email.")
        } catch {
            errorMessage = switch mode {
            case .signIn:
                String(localized: "No se pudo iniciar sesión. Revisa el correo, la contraseña y tu conexión.")
            case .signUp:
                String(localized: "No se pudo crear la cuenta. Si ya existe una con ese correo, prueba a iniciar sesión.")
            }
        }
    }

    func signOut() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await service.signOut()
            password = ""
            errorMessage = nil
            phase = .signedOut
        } catch {
            errorMessage = String(localized: "No se pudo cerrar la sesión. Inténtalo de nuevo.")
        }
    }

    /// Al cambiar entre "Iniciar sesión" y "Crear cuenta", limpiar el error.
    func modeDidChange() {
        errorMessage = nil
    }

    // MARK: - Validación

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Validación básica: la comprobación real la hace Supabase.
    static func isValidEmail(_ email: String) -> Bool {
        let address = normalizedEmail(email)
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              parts[1].contains("."),
              !parts[1].hasPrefix("."),
              !parts[1].hasSuffix("."),
              !address.contains(" ") else {
            return false
        }
        return true
    }
}
