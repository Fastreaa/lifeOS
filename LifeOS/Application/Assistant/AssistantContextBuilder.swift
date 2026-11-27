import Foundation

/// Contexto que se envía al asistente más los datos locales necesarios para
/// validar sus propuestas. Nada de esto, salvo `context`, sale del iPhone.
nonisolated struct AssistantSnapshot: Sendable {
    let context: AssistantContext
    /// "t1" → tarea. Las referencias solo valen para esta instantánea.
    let tasksByRef: [String: TaskItem]
    let today: LocalDay
    let todayBlocks: [TimeBlock]
    let dayWindow: ClosedRange<Int>
    let nowMinute: Int
}

/// Construye el contexto mínimo que se envía al asistente (D-028).
/// Lógica pura: recibe los datos, la hora y el calendario.
enum AssistantContextBuilder {
    static let maxTasks = 30
    static let maxBlocks = 30
    static let maxPendingHabits = 15

    static func make(
        pendingTasks: [TaskItem],
        todayBlocks: [TimeBlock],
        dayWindow: ClosedRange<Int>,
        habitsToday: [HabitOverview],
        wellnessToday: WellnessCheckIn?,
        includeWellness: Bool,
        now: Date,
        calendar: Calendar
    ) -> AssistantSnapshot {
        let today = LocalDay(now, calendar: calendar)
        let startOfToday = calendar.startOfDay(for: now)

        let selectedTasks = Array(
            pendingTasks
                .filter { !$0.isCompleted && !$0.isDeleted }
                .prefix(maxTasks)
        )
        var tasksByRef: [String: TaskItem] = [:]
        var tasks: [AssistantTaskInfo] = []
        for (index, task) in selectedTasks.enumerated() {
            let ref = "t\(index + 1)"
            tasksByRef[ref] = task
            tasks.append(AssistantTaskInfo(
                ref: ref,
                title: task.title,
                priority: priorityName(task.priority),
                estimatedMinutes: task.estimatedMinutes,
                dueToday: task.dueDate.map { calendar.isDate($0, inSameDayAs: now) } ?? false,
                overdue: task.dueDate.map { $0 < startOfToday } ?? false
            ))
        }

        let blocks = todayBlocks
            .filter { !$0.isDeleted }
            .sorted { $0.startMinute < $1.startMinute }
            .prefix(maxBlocks)
            .map { block in
                AssistantBlockInfo(
                    title: block.title,
                    kind: block.kind.rawValue,
                    start: clock(block.startMinute),
                    end: clock(block.endMinute)
                )
            }

        let habits = AssistantHabitsInfo(
            scheduled: habitsToday.count,
            completed: habitsToday.filter(\.progress.isCompletedToday).count,
            pending: habitsToday
                .filter { !$0.progress.isCompletedToday }
                .prefix(maxPendingHabits)
                .map(\.habit.name)
        )

        let wellness: AssistantWellnessInfo? = if includeWellness, let checkIn = wellnessToday {
            AssistantWellnessInfo(energy: checkIn.energy, mood: checkIn.mood, stress: checkIn.stress)
        } else {
            nil
        }

        let plan = DayPlan(blocks: todayBlocks, taskMinutes: 0, window: dayWindow)

        let nowMinute = MinuteOfDay.from(now, calendar: calendar)
        let context = AssistantContext(
            date: today.description,
            nowMinute: nowMinute,
            dayStartMinute: dayWindow.lowerBound,
            dayEndMinute: dayWindow.upperBound,
            // Nunca negativo: la Edge Function solo acepta de 0 a 1440 minutos.
            freeMinutes: max(0, min(1440, plan.freeMinutes)),
            tasks: tasks,
            blocks: Array(blocks),
            habits: habits,
            wellness: wellness
        )
        return AssistantSnapshot(
            context: context,
            tasksByRef: tasksByRef,
            today: today,
            todayBlocks: todayBlocks.filter { !$0.isDeleted },
            dayWindow: dayWindow,
            nowMinute: nowMinute
        )
    }

    private static func priorityName(_ priority: TaskPriority) -> String {
        switch priority {
        case .low: "low"
        case .medium: "medium"
        case .high: "high"
        }
    }

    /// 540 → "09:00"; 1440 → "24:00".
    static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
