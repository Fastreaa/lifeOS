import Foundation

/// Los ViewModels de cada módulo. Se crean una sola vez al arrancar y se
/// comparten entre pestañas: un cambio en una se ve al instante en las demás.
struct AppModels {
    let taskList: TaskListViewModel
    let habits: HabitsViewModel
    let wellness: WellnessViewModel
    let agenda: AgendaViewModel
    let profile: ProfileViewModel
    let reminders: RemindersViewModel
    let projects: ProjectsViewModel
    let account: AccountViewModel
    let sync: SyncViewModel
    let assistant: AssistantViewModel

    /// - Parameters:
    ///   - usesSystemNotifications: `false` en pruebas de interfaz: ni diálogo
    ///     de permiso ni notificaciones reales.
    ///   - usesCloud: `false` en pruebas de interfaz: nunca conectar con Supabase.
    init(
        dependencies: AppDependencies,
        suppressesOnboarding: Bool = false,
        usesSystemNotifications: Bool = true,
        usesCloud: Bool = true
    ) {
        let taskList = TaskListViewModel(repository: dependencies.taskRepository)
        let projects = ProjectsViewModel(
            repository: dependencies.projectRepository,
            taskRepository: dependencies.taskRepository
        )
        let profile = ProfileViewModel(
            repository: dependencies.profileRepository,
            suppressesOnboarding: suppressesOnboarding
        )

        self.taskList = taskList
        self.projects = projects
        self.profile = profile
        let habits = HabitsViewModel(repository: dependencies.habitRepository)
        let wellness = WellnessViewModel(repository: dependencies.wellnessRepository)
        let agenda = AgendaViewModel(repository: dependencies.timeBlockRepository)
        self.habits = habits
        self.wellness = wellness
        self.agenda = agenda
        reminders = RemindersViewModel(
            store: usesSystemNotifications
                ? UserDefaultsReminderSettingsStore()
                : InMemoryReminderSettingsStore(),
            scheduler: usesSystemNotifications
                ? UserNotificationScheduler()
                : DisabledNotificationScheduler(),
            blockRepository: dependencies.timeBlockRepository
        )

        let cloud = CloudServices.make(usesCloud: usesCloud)
        account = AccountViewModel(service: cloud.auth)
        let engine = cloud.syncGateway.map { gateway in
            SyncEngine(
                local: SwiftDataSyncStore(container: dependencies.modelContainer),
                remote: gateway,
                stateStore: UserDefaultsSyncStateStore()
            )
        }
        sync = SyncViewModel(engine: engine) { [taskList, projects, profile] in
            // La sincronización trajo cambios: recargar lo que se sincroniza.
            taskList.load()
            projects.load()
            profile.load()
        }
        assistant = AssistantViewModel(service: cloud.assistant) { [taskList, agenda, habits, wellness] includeWellness in
            // Contexto mínimo con los datos de este momento (D-028).
            AssistantContextBuilder.make(
                pendingTasks: taskList.pendingTasks,
                todayBlocks: agenda.todayBlocks,
                dayWindow: agenda.dayWindow,
                habitsToday: habits.todayItems,
                wellnessToday: wellness.todayCheckIn,
                includeWellness: includeWellness,
                now: .now,
                calendar: .current
            )
        } addBlocks: { [agenda] blocks in
            // Propuestas del plan que el usuario confirmó (D-030).
            try agenda.addBlocks(blocks)
        }
    }
}
