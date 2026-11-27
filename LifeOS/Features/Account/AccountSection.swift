import SwiftUI

/// Sección "Cuenta" de Ajustes. Los cambios se aplican al momento.
struct AccountSection: View {
    @Bindable var viewModel: AccountViewModel
    @Environment(SyncViewModel.self) private var sync

    var body: some View {
        Section {
            switch viewModel.phase {
            case .unavailable:
                Label("La cuenta y la sincronización no están configuradas en esta copia de LifeOS.",
                      systemImage: "icloud.slash")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)

            case .signedOut:
                Picker("Acción", selection: $viewModel.mode) {
                    Text("Iniciar sesión").tag(AccountViewModel.Mode.signIn)
                    Text("Crear cuenta").tag(AccountViewModel.Mode.signUp)
                }
                .pickerStyle(.segmented)
                .onChange(of: viewModel.mode) {
                    viewModel.modeDidChange()
                }

                TextField("Correo", text: $viewModel.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("account.email")

                SecureField(passwordPrompt, text: $viewModel.password)
                    .textContentType(viewModel.mode == .signUp ? .newPassword : .password)
                    .accessibilityIdentifier("account.password")

                Button {
                    Task { await viewModel.submit() }
                } label: {
                    HStack {
                        Text(viewModel.mode == .signUp ? "Crear cuenta" : "Entrar")
                        if viewModel.isWorking {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(!viewModel.canSubmit)
                .accessibilityIdentifier("account.submit")

            case .signedIn(let email):
                Label {
                    Text(email.isEmpty ? String(localized: "Sesión iniciada") : email)
                } icon: {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .foregroundStyle(Color.lifeAccent)
                }
                syncStatusRow
                Button {
                    Task { await sync.syncNow() }
                } label: {
                    Label("Sincronizar ahora", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(sync.isSyncing)
                .accessibilityIdentifier("account.syncNow")
                Button("Cerrar sesión", role: .destructive) {
                    Task { await viewModel.signOut() }
                }
                .disabled(viewModel.isWorking)
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Color.red)
            }
        } header: {
            Text("Cuenta")
        } footer: {
            Text(footer)
        }
    }

    @ViewBuilder
    private var syncStatusRow: some View {
        switch sync.status {
        case .syncing:
            HStack(spacing: 8) {
                ProgressView()
                Text("Sincronizando…")
                    .font(.subheadline)
            }
        case .synced(let date):
            Text("Sincronizado \(date.formatted(.relative(presentation: .named)))")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        case .failed(let message):
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.orange)
        case .idle, .unavailable:
            EmptyView()
        }
    }

    private var passwordPrompt: String {
        viewModel.mode == .signUp
            ? String(localized: "Contraseña (mínimo \(AccountViewModel.minimumPasswordLength) caracteres)")
            : String(localized: "Contraseña")
    }

    private var footer: String {
        switch viewModel.phase {
        case .signedIn:
            String(localized: "Tus tareas, proyectos y perfil se sincronizan con tu cuenta. Hábitos, agenda y bienestar siguen solo en este iPhone. Si cierras sesión, tus datos se quedan en el iPhone.")
        default:
            String(localized: "La cuenta es opcional: LifeOS funciona igual sin ella. LifeOS no guarda tu contraseña; la sesión queda protegida en el Llavero del iPhone.")
        }
    }
}
