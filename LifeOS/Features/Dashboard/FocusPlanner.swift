import Foundation

/// Lo que la tarjeta "Ahora toca" propone hacer en este momento (D-038).
enum FocusItem: Equatable {
    /// Un bloque de la agenda en curso.
    case currentBlock(TimeBlock)
    /// Un bloque que empieza pronto.
    case nextBlock(TimeBlock, minutesUntil: Int)
    /// De noche y sin check-in.
    case checkIn
    case task(TaskItem, reason: FocusTaskReason)
    case habit(HabitOverview)
    /// No queda nada urgente.
    case allDone
}

enum FocusTaskReason: Equatable {
    /// Quedó pendiente de un día anterior.
    case carriedOver
    case dueToday
    case important
    case next
}

/// Elige una sola cosa para "Ahora toca". Lógica pura: recibe los datos, la
/// hora y el calendario.
enum FocusPlanner {
    /// Un bloque que empieza en este margen se anuncia antes que una tarea.
    static let soonMinutes = 30

    static func suggest(
        blocks: [TimeBlock],
        pendingTasks: [TaskItem],
        habitsToday: [HabitOverview],
        hasCheckInToday: Bool,
        now: Date,
        calendar: Calendar
    ) -> FocusItem {
        let minute = MinuteOfDay.from(now, calendar: calendar)
        let activeBlocks = blocks.filter { !$0.isDeleted }.sorted { $0.startMinute < $1.startMinute }
        let isNight = DayPeriod(date: now, calendar: calendar) == .night
        let tasks = pendingTasks.filter { !$0.isCompleted && !$0.isDeleted }
        let pendingHabits = habitsToday.filter { $0.progress.isScheduledToday && !$0.progress.isCompletedToday }
        let startOfToday = calendar.startOfDay(for: now)

        // 1. Lo que está pasando ahora o empieza muy pronto.
        if let current = activeBlocks.first(where: { $0.startMinute <= minute && minute < $0.endMinute }) {
            return .currentBlock(current)
        }
        if let next = activeBlocks.first(where: { $0.startMinute > minute }),
           next.startMinute - minute <= soonMinutes {
            return .nextBlock(next, minutesUntil: next.startMinute - minute)
        }

        // 2. De noche, cerrar el día con calma.
        if isNight && !hasCheckInToday {
            return .checkIn
        }

        // 3. Tareas con fecha: primero lo que quedó de antes, luego lo de hoy.
        if let carried = tasks.first(where: { ($0.dueDate.map { $0 < startOfToday }) ?? false }) {
            return .task(carried, reason: .carriedOver)
        }
        if let dueToday = tasks.first(where: { $0.dueDate.map { calendar.isDate($0, inSameDayAs: now) } ?? false }) {
            return .task(dueToday, reason: .dueToday)
        }

        // 4. De noche, los hábitos que faltan antes que el resto de tareas.
        if isNight, let habit = pendingHabits.first {
            return .habit(habit)
        }

        // 5. El resto.
        if let important = tasks.first(where: { $0.priority == .high }) {
            return .task(important, reason: .important)
        }
        if let habit = pendingHabits.first {
            return .habit(habit)
        }
        if let next = tasks.first {
            return .task(next, reason: .next)
        }
        return .allDone
    }
}
