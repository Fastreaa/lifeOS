import Foundation

/// Tarjetas de la pantalla Hoy que cambian de orden según la hora (D-038).
enum DashboardCard: CaseIterable, Hashable {
    case tasks
    case agenda
    case habits
    case wellness
}

enum DashboardLayout {
    /// Mañana: primero la agenda. Tarde: las tareas. Noche: cerrar el día con
    /// el check-in y los hábitos.
    static func order(for period: DayPeriod) -> [DashboardCard] {
        switch period {
        case .morning: [.agenda, .tasks, .habits, .wellness]
        case .afternoon: [.tasks, .agenda, .habits, .wellness]
        case .night: [.wellness, .habits, .tasks, .agenda]
        }
    }
}

/// Mensajes breves al completar algo. Siempre en positivo (D-038).
enum CelebrationMessages {
    static let messages = [
        "¡Una menos! 🎉",
        "¡Bien hecho! ✨",
        "Paso a paso 💪",
        "¡Lo lograste! 🌟",
        "Sigue así 🙌"
    ]
    static let dayComplete = "¡Día completado! 🥳"

    /// Va rotando los mensajes; si ya no queda nada pendiente, celebra el día.
    static func message(number: Int, isDayComplete: Bool) -> String {
        if isDayComplete { return dayComplete }
        return messages[((number % messages.count) + messages.count) % messages.count]
    }
}
