import XCTest
@testable import LifeOS

/// Servicio de autenticación falso: guarda cuentas en memoria, sin red.
nonisolated final class FakeAuthService: AuthService {
    let configured: Bool
    var storedUser: AuthUser?
    var requiresConfirmation = false
    private(set) var accounts: [String: String] = [:]

    init(configured: Bool = true, storedUser: AuthUser? = nil, accounts: [String: String] = [:]) {
        self.configured = configured
        self.storedUser = storedUser
        self.accounts = accounts
    }

    @MainActor var isConfigured: Bool { configured }

    @MainActor func currentUser() async -> AuthUser? { storedUser }

    @MainActor func signUp(email: String, password: String) async throws -> AuthUser {
        if requiresConfirmation { throw AuthServiceError.emailConfirmationRequired }
        guard accounts[email] == nil else { throw URLError(.badServerResponse) }
        accounts[email] = password
        let user = AuthUser(id: UUID(), email: email)
        storedUser = user
        return user
    }

    @MainActor func signIn(email: String, password: String) async throws -> AuthUser {
        guard accounts[email] == password else { throw URLError(.userAuthenticationRequired) }
        let user = AuthUser(id: UUID(), email: email)
        storedUser = user
        return user
    }

    @MainActor func signOut() async throws {
        storedUser = nil
    }
}

@MainActor
final class AccountViewModelTests: XCTestCase {
    func test_unconfigured_isUnavailable() async {
        let viewModel = AccountViewModel(service: FakeAuthService(configured: false))

        await viewModel.load()

        XCTAssertEqual(viewModel.phase, .unavailable)
    }

    func test_load_restoresSavedSession() async {
        let user = AuthUser(id: UUID(), email: "ana@example.com")
        let viewModel = AccountViewModel(service: FakeAuthService(storedUser: user))

        await viewModel.load()

        XCTAssertEqual(viewModel.phase, .signedIn(email: "ana@example.com"))
    }

    func test_signUp_normalizesEmailAndSignsIn() async {
        let service = FakeAuthService()
        let viewModel = AccountViewModel(service: service)
        await viewModel.load()

        viewModel.mode = .signUp
        viewModel.email = "  Ana@Example.com "
        viewModel.password = "contraseña-segura"
        await viewModel.submit()

        XCTAssertEqual(viewModel.phase, .signedIn(email: "ana@example.com"))
        XCTAssertEqual(service.accounts["ana@example.com"], "contraseña-segura")
        XCTAssertTrue(viewModel.password.isEmpty)
    }

    func test_signUp_withShortPassword_isRejectedLocally() async {
        let service = FakeAuthService()
        let viewModel = AccountViewModel(service: service)

        viewModel.mode = .signUp
        viewModel.email = "ana@example.com"
        viewModel.password = "corta"

        XCTAssertFalse(viewModel.canSubmit)
        await viewModel.submit()
        XCTAssertTrue(service.accounts.isEmpty)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_signIn_wrongPassword_staysSignedOut() async {
        let viewModel = AccountViewModel(service: FakeAuthService(accounts: ["ana@example.com": "correcta123"]))
        await viewModel.load()

        viewModel.email = "ana@example.com"
        viewModel.password = "incorrecta"
        await viewModel.submit()

        XCTAssertEqual(viewModel.phase, .signedOut)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_signIn_rightPassword_signsIn() async {
        let viewModel = AccountViewModel(service: FakeAuthService(accounts: ["ana@example.com": "correcta123"]))
        await viewModel.load()

        viewModel.email = "ana@example.com"
        viewModel.password = "correcta123"
        await viewModel.submit()

        XCTAssertEqual(viewModel.phase, .signedIn(email: "ana@example.com"))
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_confirmationRequired_explainsHowToFix() async {
        let service = FakeAuthService()
        service.requiresConfirmation = true
        let viewModel = AccountViewModel(service: service)

        viewModel.mode = .signUp
        viewModel.email = "ana@example.com"
        viewModel.password = "contraseña-segura"
        await viewModel.submit()

        XCTAssertEqual(viewModel.phase, .signedOut)
        XCTAssertTrue(viewModel.errorMessage?.contains("Confirm email") == true)
    }

    func test_signOut_returnsToSignedOut() async {
        let user = AuthUser(id: UUID(), email: "ana@example.com")
        let viewModel = AccountViewModel(service: FakeAuthService(storedUser: user))
        await viewModel.load()

        await viewModel.signOut()

        XCTAssertEqual(viewModel.phase, .signedOut)
    }

    func test_emailValidation() {
        XCTAssertTrue(AccountViewModel.isValidEmail("ana@example.com"))
        XCTAssertFalse(AccountViewModel.isValidEmail("ana@example"))
        XCTAssertFalse(AccountViewModel.isValidEmail("@example.com"))
        XCTAssertFalse(AccountViewModel.isValidEmail("ana @example.com"))
    }
}
