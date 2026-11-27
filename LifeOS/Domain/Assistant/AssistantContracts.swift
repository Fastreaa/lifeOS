import Foundation

/// Lo que la app envía al asistente. Su forma es la frontera de privacidad
/// (D-028): no existe ningún campo para notas, así que nunca pueden enviarse.
nonisolated struct AssistantContext: Encodable, Equatable, Sendable {
    /// Día en formato AAAA-MM-DD.
    let date: String
    let nowMinute: Int
    let dayStartMinute: Int
    let dayEndMinute: Int
    let freeMinutes: Int
    let tasks: [AssistantTaskInfo]
    let blocks: [AssistantBlockInfo]
    let habits: AssistantHabitsInfo
    /// Solo si el usuario activó "Compartir mi bienestar".
    let wellness: AssistantWellnessInfo?
}

nonisolated struct AssistantTaskInfo: Encodable, Equatable, Sendable {
    /// Referencia corta ("t1", "t2"…) para que el asistente nombre la tarea
    /// sin enviar su identificador (D-030).
    let ref: String
    let title: String
    /// "low", "medium" o "high".
    let priority: String
    let estimatedMinutes: Int?
    let dueToday: Bool
    let overdue: Bool
}

nonisolated struct AssistantBlockInfo: Encodable, Equatable, Sendable {
    let title: String
    let kind: String
    /// "HH:MM".
    let start: String
    let end: String
}

nonisolated struct AssistantHabitsInfo: Encodable, Equatable, Sendable {
    let scheduled: Int
    let completed: Int
    let pending: [String]
}

nonisolated struct AssistantWellnessInfo: Encodable, Equatable, Sendable {
    let energy: Int
    let mood: Int
    let stress: Int
}

/// Resumen generado por el asistente.
nonisolated struct AssistantSummary: Equatable, Sendable {
    let text: String
    /// Consultas que quedan hoy, si el servidor lo indica.
    let remainingToday: Int?
    let generatedAt: Date
}

// MARK: - Propuestas de plan (D-030)

nonisolated enum PlanProposalType: String, Sendable {
    /// Hacer una tarea pendiente en un horario.
    case task
    /// Un descanso.
    case rest
}

/// Propuesta tal como llega del asistente. Todavía no está validada: la app
/// la revisa con `PlanProposalValidator` antes de mostrarla como aplicable.
nonisolated struct PlanProposal: Equatable, Sendable {
    let type: PlanProposalType
    /// Referencia de la tarea ("t1"…), solo en propuestas de tipo `task`.
    let ref: String?
    let kind: BlockKind?
    let startMinute: Int
    let endMinute: Int
    let reason: String
}

nonisolated struct AssistantPlan: Equatable, Sendable {
    let note: String
    let proposals: [PlanProposal]
    let remainingToday: Int?
}

nonisolated enum AssistantError: Error, Equatable, Sendable {
    case notConfigured
    case notSignedIn
    case limitReached
    case invalidRequest
    case unavailable
}

/// Contrato del asistente. Solo `Infrastructure/Supabase` sabe que detrás hay
/// una Edge Function y la API de Claude.
@MainActor
protocol AssistantService {
    var isConfigured: Bool { get }
    func dailySummary(for context: AssistantContext) async throws -> AssistantSummary
    func planDay(for context: AssistantContext) async throws -> AssistantPlan
    /// Conversación con Choppa: últimos turnos y contexto mínimo (D-035).
    func chat(turns: [ChatTurn], context: AssistantContext) async throws -> ChatReply
}
