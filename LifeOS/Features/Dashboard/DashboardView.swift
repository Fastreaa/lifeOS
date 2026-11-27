import SwiftUI

struct DashboardView: View {
    @Bindable var viewModel: TaskListViewModel
    let habits: HabitsViewModel
    let wellness: WellnessViewModel
    let agenda: AgendaViewModel
    let profile: ProfileViewModel
    let reminders: RemindersViewModel
    let projects: ProjectsViewModel
    let onSelectTab: (AppTab) -> Void
    /// Abre el panel de Choppa. `nil` si el asistente no está disponible.
    var onAskChoppa: (() -> Void)? = nil

    @State private var formMode: TaskFormMode?
    @State private var blockFormMode: BlockFormMode?
    @State private var habitFormMode: HabitFormMode?
    @State private var celebration: Celebration?
    @State private var celebrationCount = 0
    @State private var checkInSheet: CheckInSheet?
    @State private var isShowingSettings = false
    @Environment(\.scenePhase) private var scenePhase

    // El cuerpo se divide en piezas pequeñas: una sola cadena con todos los
    // modificadores es demasiado para el compilador ("unable to type-check
    // this expression in reasonable time").
    var body: some View {
        NavigationStack {
            withLifecycle(withSheets(withForms(withCelebration(page))))
                .toolbar { toolbarItems }
        }
    }

    /// La página con su búsqueda y el aviso de deshacer.
    private var page: some View {
        TimelineView(.everyMinute) { context in
            content(at: context.date)
                .navigationTitle(title(at: context.date))
        }
        .searchable(text: $viewModel.searchText, prompt: Text("Buscar tareas"))
        .safeAreaInset(edge: .bottom) {
            undoBanner
        }
        .animation(.default, value: viewModel.recentlyDeleted?.id)
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                isShowingSettings = true
            } label: {
                Label("Ajustes", systemImage: "gearshape")
            }
            .accessibilityIdentifier("dashboard.settings")
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                formMode = .create
            } label: {
                Label("Nueva tarea", systemImage: "plus")
            }
            .accessibilityIdentifier("dashboard.addTask")
        }
    }

    /// Vibración y mensaje breve al completar tareas o hábitos (D-038).
    private func withCelebration<Content: View>(_ content: Content) -> some View {
        content
            .sensoryFeedback(.success, trigger: viewModel.completedTasks.count) { old, new in
                new > old
            }
            .sensoryFeedback(.success, trigger: habits.completedTodayCount) { old, new in
                new > old
            }
            .onChange(of: viewModel.completedTasks.count) { old, new in
                if new > old { celebrate() }
            }
            .onChange(of: habits.completedTodayCount) { old, new in
                if new > old { celebrate() }
            }
            .overlay(alignment: .top) {
                celebrationToast
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: celebration)
            .task(id: celebration?.id) {
                await autoDismissCelebration()
            }
    }

    @ViewBuilder
    private var celebrationToast: some View {
        if let celebration {
            CelebrationToast(celebration: celebration)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    /// Formularios de creación: tarea, bloque y hábito.
    private func withForms<Content: View>(_ content: Content) -> some View {
        content
            .sheet(item: $formMode) { mode in
                TaskFormView(mode: mode, projects: projects.projects) { draft in
                    try save(draft, mode: mode)
                }
            }
            .sheet(item: $blockFormMode) { mode in
                BlockFormView(mode: mode) { draft in
                    // Desde Hoy, el bloque siempre es para hoy.
                    agenda.showToday()
                    try agenda.create(draft)
                }
            }
            .sheet(item: $habitFormMode) { mode in
                HabitFormView(mode: mode) { draft in
                    try habits.create(draft)
                }
            }
    }

    /// Ajustes, check-in y avisos de error.
    private func withSheets<Content: View>(_ content: Content) -> some View {
        content
            .sheet(isPresented: $isShowingSettings) {
                SettingsView(viewModel: profile, reminders: reminders)
            }
            .sheet(item: $checkInSheet) { sheet in
                CheckInFormView(sheet: sheet) { draft in
                    try wellness.save(draft, for: sheet.day)
                }
            }
            .alert("Algo salió mal", isPresented: $viewModel.isShowingError) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
    }

    /// Carga al aparecer, al volver a la app y el temporizador de deshacer.
    private func withLifecycle<Content: View>(_ content: Content) -> some View {
        content
            .task {
                loadAll()
            }
            .task(id: viewModel.recentlyDeleted?.id) {
                await autoDismissUndo()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    loadAll()
                }
            }
    }

    /// "Buenas tardes" o "Buenas tardes, Ana" si el usuario dio su nombre.
    private func title(at date: Date) -> Text {
        let greeting = DayPeriod(date: date).greeting
        if let name = profile.displayName {
            return Text("\(Text(greeting)), \(name)")
        }
        return Text(greeting)
    }

    private func loadAll() {
        viewModel.load()
        habits.load()
        wellness.load()
        agenda.load()
        projects.load()
    }

    // MARK: - Contenido

    @ViewBuilder
    private func content(at date: Date) -> some View {
        if viewModel.hasNoSearchResults {
            ContentUnavailableView.search(text: viewModel.searchText)
        } else {
            List {
                if !viewModel.isSearching {
                    Section {
                        QuickActionsRow(actions: quickActions)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                    } header: {
                        Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    }
                    Section {
                        focusCard(at: date)
                    }
                    // Las tarjetas cambian de orden según la hora (D-038).
                    ForEach(DashboardLayout.order(for: DayPeriod(date: date)), id: \.self) { card in
                        Section {
                            cardView(card, at: date)
                        }
                    }
                }

                if viewModel.isEmpty {
                    Section("Tareas") {
                        emptyTasksRow
                    }
                } else {
                    if !viewModel.visiblePendingTasks.isEmpty {
                        Section("Pendientes") {
                            ForEach(viewModel.visiblePendingTasks) { task in
                                row(for: task)
                            }
                        }
                    }
                    if !viewModel.visibleCompletedTasks.isEmpty {
                        Section("Completadas") {
                            ForEach(viewModel.visibleCompletedTasks) { task in
                                row(for: task)
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier("dashboard.taskList")
        }
    }

    @ViewBuilder
    private func cardView(_ card: DashboardCard, at date: Date) -> some View {
        switch card {
        case .tasks:
            TodayTasksCard(summary: viewModel.summary(at: date))
        case .agenda:
            TodayAgendaCard(
                viewModel: agenda,
                taskMinutes: viewModel.summary(at: date).estimatedMinutesDueToday,
                now: date
            ) {
                onSelectTab(.agenda)
            }
        case .habits:
            TodayHabitsCard(viewModel: habits) {
                onSelectTab(.habits)
            }
        case .wellness:
            TodayWellnessCard(viewModel: wellness) {
                openCheckIn()
            }
        }
    }

    // MARK: - Acciones rápidas y "Ahora toca" (D-038)

    private var quickActions: [QuickAction] {
        var actions = [
            QuickAction(id: "task", title: "Tarea", systemImage: "checklist", tint: .lifeTasks) {
                formMode = .create
            },
            QuickAction(id: "block", title: "Bloque", systemImage: "calendar.badge.plus", tint: .lifeAccent) {
                blockFormMode = .create
            },
            QuickAction(id: "habit", title: "Hábito", systemImage: "repeat", tint: .lifeHabits) {
                habitFormMode = .create
            },
            QuickAction(id: "checkIn", title: "Check-in", systemImage: "heart.text.square", tint: .lifeWellness) {
                openCheckIn()
            }
        ]
        if let onAskChoppa {
            actions.append(
                QuickAction(id: "choppa", title: "Choppa", systemImage: "sparkles", tint: .lifeAccent, action: onAskChoppa)
            )
        }
        return actions
    }

    @ViewBuilder
    private func focusCard(at date: Date) -> some View {
        let item = FocusPlanner.suggest(
            blocks: agenda.todayBlocks,
            pendingTasks: viewModel.pendingTasks,
            habitsToday: habits.todayItems,
            hasCheckInToday: wellness.todayCheckIn != nil,
            now: date,
            calendar: .current
        )
        switch item {
        case .currentBlock, .nextBlock:
            FocusCard(item: item, primaryTitle: "Ver agenda") { onSelectTab(.agenda) }
        case .checkIn:
            FocusCard(item: item, primaryTitle: "Registrar") { openCheckIn() }
        case .task(let task, _):
            FocusCard(
                item: item,
                primaryTitle: "Hecho",
                onPrimary: { viewModel.toggleCompletion(of: task) },
                secondaryTitle: "Abrir",
                onSecondary: { formMode = .edit(task) }
            )
        case .habit(let overview):
            FocusCard(item: item, primaryTitle: "Marcar como hecho") { habits.toggleToday(overview.habit) }
        case .allDone:
            FocusCard(item: item, primaryTitle: "Añadir una tarea") { formMode = .create }
        }
    }

    private func openCheckIn() {
        checkInSheet = CheckInSheet(
            day: wellness.today,
            existing: wellness.todayCheckIn,
            isToday: true
        )
    }

    // MARK: - Celebración

    private func celebrate() {
        let isDayComplete = viewModel.pendingTasks.isEmpty
            && habits.completedTodayCount >= habits.scheduledTodayCount
        celebration = Celebration(text: CelebrationMessages.message(number: celebrationCount, isDayComplete: isDayComplete))
        celebrationCount += 1
    }

    /// Oculta el mensaje tras 2 segundos; si llega otro antes, se reinicia.
    private func autoDismissCelebration() async {
        guard celebration != nil else { return }
        do {
            try await Task.sleep(for: .seconds(2))
            celebration = nil
        } catch {
            // Llegó otro mensaje: no hay nada que hacer.
        }
    }

    private var emptyTasksRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max")
                .font(.title2)
                .foregroundStyle(Color.lifeTasks)
            VStack(alignment: .leading, spacing: 2) {
                Text("Tu día está despejado")
                    .font(.headline)
                Text("Cuando quieras, añade una tarea con el botón +.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dashboard.emptyState")
    }

    private func row(for task: TaskItem) -> some View {
        TaskRowView(task: task, project: projects.project(withID: task.projectID)) {
            viewModel.toggleCompletion(of: task)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            formMode = .edit(task)
        }
        .swipeActions(edge: .leading) {
            Button {
                viewModel.toggleCompletion(of: task)
            } label: {
                if task.isCompleted {
                    Label("Reabrir", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Completar", systemImage: "checkmark")
                }
            }
            .tint(Color.green)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                viewModel.delete(task)
            } label: {
                Label("Borrar", systemImage: "trash")
            }
        }
    }

    // MARK: - Deshacer

    @ViewBuilder
    private var undoBanner: some View {
        if let deleted = viewModel.recentlyDeleted {
            UndoBanner(taskTitle: deleted.title) {
                viewModel.undoDelete()
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Oculta el aviso tras 5 segundos. Si antes se pulsa Deshacer o se borra
    /// otra tarea, SwiftUI cancela esta espera y no se oculta nada por error.
    private func autoDismissUndo() async {
        guard viewModel.recentlyDeleted != nil else { return }
        do {
            try await Task.sleep(for: .seconds(5))
            viewModel.dismissUndo()
        } catch {
            // Espera cancelada: no hay nada que hacer.
        }
    }

    // MARK: - Guardar

    private func save(_ draft: TaskDraft, mode: TaskFormMode) throws {
        switch mode {
        case .create:
            try viewModel.create(draft)
        case .edit(let task):
            try viewModel.update(task, with: draft)
        }
    }
}

#if DEBUG
#Preview("Con datos") {
    DashboardView(
        viewModel: TaskListViewModel(repository: PreviewTaskRepository.sample),
        habits: HabitsViewModel(repository: PreviewHabitRepository.sample),
        wellness: WellnessViewModel(repository: PreviewWellnessRepository.sample),
        agenda: AgendaViewModel(repository: PreviewTimeBlockRepository.sample),
        profile: ProfileViewModel(repository: PreviewProfileRepository(), suppressesOnboarding: true),
        reminders: RemindersViewModel(
            store: InMemoryReminderSettingsStore(),
            scheduler: DisabledNotificationScheduler(),
            blockRepository: PreviewTimeBlockRepository()
        ),
        projects: ProjectsViewModel(repository: PreviewProjectRepository(), taskRepository: PreviewTaskRepository()),
        onSelectTab: { _ in }
    )
}

#Preview("Vacío") {
    DashboardView(
        viewModel: TaskListViewModel(repository: PreviewTaskRepository()),
        habits: HabitsViewModel(repository: PreviewHabitRepository()),
        wellness: WellnessViewModel(repository: PreviewWellnessRepository()),
        agenda: AgendaViewModel(repository: PreviewTimeBlockRepository()),
        profile: ProfileViewModel(repository: PreviewProfileRepository(), suppressesOnboarding: true),
        reminders: RemindersViewModel(
            store: InMemoryReminderSettingsStore(),
            scheduler: DisabledNotificationScheduler(),
            blockRepository: PreviewTimeBlockRepository()
        ),
        projects: ProjectsViewModel(repository: PreviewProjectRepository(), taskRepository: PreviewTaskRepository()),
        onSelectTab: { _ in }
    )
}
#endif
