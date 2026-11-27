import Foundation
import Supabase

/// Habla con la Edge Function `assistant` (D-029, D-030, D-035).
/// El SDK añade el token de la sesión a la petición; la clave de Claude nunca
/// llega a la app.
nonisolated final class SupabaseAssistantService: AssistantService {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    @MainActor
    var isConfigured: Bool { true }

    @MainActor
    func dailySummary(for context: AssistantContext) async throws -> AssistantSummary {
        let response: AssistantSummaryResponse = try await invoke(action: "daily_summary", context: context)
        return AssistantSummary(text: response.summary, remainingToday: response.remainingToday, generatedAt: Date())
    }

    @MainActor
    func planDay(for context: AssistantContext) async throws -> AssistantPlan {
        let response: AssistantPlanResponse = try await invoke(action: "plan_day", context: context)
        let proposals = response.proposals.compactMap { item -> PlanProposal? in
            guard let type = PlanProposalType(rawValue: item.type),
                  let start = Self.minute(from: item.start),
                  let end = Self.minute(from: item.end) else { return nil }
            return PlanProposal(
                type: type,
                ref: item.ref,
                kind: item.kind.flatMap(BlockKind.init(rawValue:)),
                startMinute: start,
                endMinute: end,
                reason: item.reason
            )
        }
        return AssistantPlan(note: response.note, proposals: proposals, remainingToday: response.remainingToday)
    }

    @MainActor
    func chat(turns: [ChatTurn], context: AssistantContext) async throws -> ChatReply {
        let response: AssistantChatResponse = try await invoke(
            AssistantChatRequest(context: context, messages: turns)
        )
        let proposals = response.actions.map { item -> ChatProposal in
            var proposal = ChatProposal(type: item.type)
            proposal.ref = item.ref
            proposal.title = item.title
            proposal.priority = item.priority
            proposal.estimatedMinutes = item.estimatedMinutes
            proposal.dueToday = item.dueToday
            proposal.startMinute = item.start.flatMap(Self.minute(from:))
            proposal.endMinute = item.end.flatMap(Self.minute(from:))
            proposal.kind = item.kind
            proposal.habit = item.habit
            proposal.energy = item.energy
            proposal.mood = item.mood
            proposal.stress = item.stress
            proposal.sleepHours = item.sleepHours
            return proposal
        }
        return ChatReply(text: response.reply, proposals: proposals, remainingToday: response.remainingToday)
    }

    @MainActor
    private func invoke<Response: Decodable>(action: String, context: AssistantContext) async throws -> Response {
        try await invoke(AssistantRequest(action: action, context: context))
    }

    @MainActor
    private func invoke<Body: Encodable & Sendable, Response: Decodable>(_ body: Body) async throws -> Response {
        guard (try? await client.auth.session) != nil else {
            throw AssistantError.notSignedIn
        }
        do {
            let response: Response = try await client.functions.invoke(
                "assistant",
                options: FunctionInvokeOptions(body: body)
            )
            return response
        } catch let FunctionsError.httpError(code, _) {
            switch code {
            case 401: throw AssistantError.notSignedIn
            case 429: throw AssistantError.limitReached
            case 400, 413: throw AssistantError.invalidRequest
            default: throw AssistantError.unavailable
            }
        } catch {
            throw AssistantError.unavailable
        }
    }

    /// "09:30" → 570; "24:00" → 1440. `nil` si el formato no es válido.
    static func minute(from text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...24).contains(hour), (0..<60).contains(minute) else { return nil }
        let total = hour * 60 + minute
        return total <= MinuteOfDay.endOfDay ? total : nil
    }
}

nonisolated struct AssistantRequest: Encodable, Sendable {
    let action: String
    let context: AssistantContext
}

nonisolated struct AssistantChatRequest: Encodable, Sendable {
    let action = "chat"
    let context: AssistantContext
    let messages: [ChatTurn]
}

nonisolated struct AssistantChatResponse: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let type: String
        let ref: String?
        let title: String?
        let priority: String?
        let estimatedMinutes: Int?
        let dueToday: Bool?
        let start: String?
        let end: String?
        let kind: String?
        let habit: String?
        let energy: Int?
        let mood: Int?
        let stress: Int?
        let sleepHours: Double?
    }

    let reply: String
    let actions: [Item]
    let remainingToday: Int?
}

nonisolated struct AssistantSummaryResponse: Decodable, Sendable {
    let summary: String
    let remainingToday: Int?
}

nonisolated struct AssistantPlanResponse: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let type: String
        let ref: String?
        let start: String
        let end: String
        let kind: String?
        let reason: String
    }

    let note: String
    let proposals: [Item]
    let remainingToday: Int?
}
