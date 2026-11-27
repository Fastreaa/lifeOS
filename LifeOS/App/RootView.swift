import SwiftUI

/// Pestañas de la app.
enum AppTab: Hashable {
    case today
    case agenda
    case projects
    case habits
    case wellness
}

/// Navegación principal de la app: una pestaña por módulo.
struct RootView: View {
    let models: AppModels

    @State private var selection: AppTab = .today
    @State private var isShowingChoppa = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let profile = Bindable(models.profile)
        TabView(selection: $selection) {
            Tab("Hoy", systemImage: "sun.max", value: AppTab.today) {
                DashboardView(
                    viewModel: models.taskList,
                    habits: models.habits,
                    wellness: models.wellness,
                    agenda: models.agenda,
                    profile: models.profile,
                    reminders: models.reminders,
                    projects: models.projects,
                    onSelectTab: { tab in selection = tab },
                    onAskChoppa: models.assistant.isAvailable ? { isShowingChoppa = true } : nil
                )
            }
            Tab("Agenda", systemImage: "calendar", value: AppTab.agenda) {
                AgendaView(viewModel: models.agenda, taskList: models.taskList)
            }
            Tab("Proyectos", systemImage: "folder", value: AppTab.projects) {
                ProjectsView(viewModel: models.projects, taskList: models.taskList)
            }
            Tab("Hábitos", systemImage: "repeat", value: AppTab.habits) {
                HabitsView(viewModel: models.habits)
            }
            Tab("Bienestar", systemImage: "heart.text.square", value: AppTab.wellness) {
                WellnessView(viewModel: models.wellness)
            }
        }
        .overlay {
            // Choppa flota sobre todas las pestañas (D-032).
            FloatingChoppa(viewModel: models.assistant, chat: models.chat, isShowingPanel: $isShowingChoppa)
        }
        .tint(Color.lifeAccent)
        .environment(models.account)
        .environment(models.sync)
        .task {
            models.profile.load()
            await models.reminders.load()
            await models.account.load()
        }
        .onChange(of: scenePhase) { _, phase in
            // Al volver a la app: releer el permiso (pudo cambiar en los
            // Ajustes del iPhone) y recalcular los avisos.
            if phase == .active {
                Task { await models.reminders.load() }
                Task { await models.sync.syncNow() }
            } else if phase == .background {
                // Intento de subir los últimos cambios. Puede no terminar si
                // iOS suspende la app; en ese caso se suben la próxima vez.
                Task { await models.sync.syncNow() }
            }
        }
        .onChange(of: models.account.phase) { _, phase in
            // Al iniciar sesión (o restaurarse la sesión al abrir), sincronizar.
            if case .signedIn = phase {
                Task { await models.sync.syncNow() }
            }
        }
        .onChange(of: models.agenda.todayBlocks) {
            Task { await models.reminders.reschedule() }
        }
        .onChange(of: models.agenda.blocks) {
            Task { await models.reminders.reschedule() }
        }
        .onChange(of: models.profile.profile.dayWindow, initial: true) { _, window in
            // La agenda calcula el tiempo libre con el horario del usuario.
            models.agenda.dayWindow = window
        }
        .fullScreenCover(isPresented: profile.isShowingOnboarding) {
            OnboardingView(viewModel: models.profile)
        }
    }
}
