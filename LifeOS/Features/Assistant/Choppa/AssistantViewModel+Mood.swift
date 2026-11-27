import Foundation

extension AssistantViewModel {
    /// Ánimo de Choppa según lo que está haciendo el asistente.
    var spiritMood: SpiritMood {
        spiritMood(hour: Calendar.current.component(.hour, from: .now))
    }

    func spiritMood(hour: Int) -> SpiritMood {
        if isLoading || isPlanning { return .thinking }
        if case .loaded = status { return .happy }
        if case .applied = planStatus { return .happy }
        // De noche, tranquilo y con sueño (de 23:00 a 5:59).
        if hour >= 23 || hour < 6 { return .sleepy }
        return .calm
    }
}
