import SwiftUI

extension ChatAction {
    var title: String {
        switch self {
        case .createTask: String(localized: "Crear tarea")
        case .scheduleBlock: String(localized: "Añadir a tu agenda de hoy")
        case .completeHabit: String(localized: "Marcar hábito como hecho")
        case .checkIn: String(localized: "Registrar tu check-in")
        }
    }

    var symbolName: String {
        switch self {
        case .createTask: "checklist"
        case .scheduleBlock: "calendar.badge.plus"
        case .completeHabit: "checkmark.circle"
        case .checkIn: "heart.text.square"
        }
    }

    var detail: String {
        switch self {
        case let .createTask(title, priority, minutes, dueToday):
            var parts = ["«\(title)»", Self.priorityLabel(priority)]
            if let minutes { parts.append(String(localized: "\(minutes) min")) }
            if dueToday { parts.append(String(localized: "vence hoy")) }
            return parts.joined(separator: " · ")
        case let .scheduleBlock(title, _, start, end):
            return "\(AssistantContextBuilder.clock(start))–\(AssistantContextBuilder.clock(end)) · \(title)"
        case let .completeHabit(name):
            return name
        case let .checkIn(energy, mood, stress, sleepHours):
            var parts = [
                String(localized: "Energía \(energy)"),
                String(localized: "Ánimo \(mood)"),
                String(localized: "Estrés \(stress)")
            ]
            if let sleepHours {
                parts.append(String(localized: "\(sleepHours.formatted(.number.precision(.fractionLength(0...1)))) h de sueño"))
            }
            return parts.joined(separator: " · ")
        }
    }

    private static func priorityLabel(_ priority: String) -> String {
        switch priority {
        case "high": String(localized: "prioridad alta")
        case "low": String(localized: "prioridad baja")
        default: String(localized: "prioridad media")
        }
    }
}
