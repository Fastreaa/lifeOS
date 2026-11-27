import Foundation

/// Asistente no disponible: sin configuración de Supabase o en pruebas de interfaz.
nonisolated final class UnconfiguredAssistantService: AssistantService {
    @MainActor
    var isConfigured: Bool { false }

    @MainActor
    func dailySummary(for context: AssistantContext) async throws -> AssistantSummary {
        throw AssistantError.notConfigured
    }

    @MainActor
    func planDay(for context: AssistantContext) async throws -> AssistantPlan {
        throw AssistantError.notConfigured
    }
}
