import Foundation

/// Identidad del asistente de LifeOS (D-032).
enum AssistantPersona {
    static let name = "Choppa"
}

/// Preferencias del avatar, guardadas solo en este iPhone.
enum ChoppaSettings {
    static let isVisibleKey = "lifeos.choppa.isVisible"
    static let cornerKey = "lifeos.choppa.corner"
}
