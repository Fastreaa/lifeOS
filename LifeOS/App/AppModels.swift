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
    let chat: ChatViewModel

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
        // Contexto mínimo con los datos de este momento (D-028).
        let makeSnapshot: (Bool) -> AssistantSnapshot = { [taskList, agenda, habits, wellness] includeWellness in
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
        }
        let assistant = AssistantViewModel(service: cloud.assistant, makeSnapshot: makeSnapshot) { [agenda] blocks in
            // Propuestas del plan que el usuario confirmó (D-030).
            try agenda.addBlocks(blocks)
        }
        self.assistant = assistant

        // Acciones del chat: mismas reglas que el resto de la app (D-035).
        let handlers = ChatActionHandlers(
            createTask: { [taskList] title, priority, minutes, dueToday in
                var draft = TaskDraft()
                draft.title = title
                draft.priority = priority
                if let minutes {
                    draft.hasEstimate = true
                    draft.estimatedMinutes = minutes
                }
                draft.hasDueDate = dueToday
                try taskList.create(draft)
            },
            addBlock: { [agenda] block in
                try agenda.addBlocks([block])
            },
            completeHabit: { [habits] name in
                guard let item = habits.todayItems.first(where: {
                    $0.habit.name == name && !$0.progress.isCompletedToday
                }) else { return false }
                habits.toggleToday(item.habit)
                return true
            },
            checkIn: { [wellness] energy, mood, stress, sleepHours in
                // Parte del check-in de hoy si existe: conserva la nota.
                var draft = wellness.todayCheckIn.map { CheckInDraft(checkIn: $0) } ?? CheckInDraft()
                draft.energy = energy
                draft.mood = mood
                draft.stress = stress
                if let sleepHours {
                    draft.hasSleep = true
                    draft.sleepHours = sleepHours
                }
                try wellness.save(draft, for: LocalDay(.now, calendar: .current))
            }
        )
        chat = ChatViewModel(
            service: cloud.assistant,
            store: cloud.assistant.isConfigured ? FileChatStore.standard() : InMemoryChatStore(),
            makeSnapshot: makeSnapshot,
            includeWellness: { [assistant] in assistant.includeWellness },
            handlers: handlers
        )
    }
}
