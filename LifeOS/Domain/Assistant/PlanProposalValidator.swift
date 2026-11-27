import Foundation

/// Motivo por el que una propuesta no se puede aplicar.
nonisolated enum ProposalIssue: Equatable, Sendable {
    case unknownTask
    case duplicateTask
    case invalidTime
    case outsideDay
    case inPast
    case overlapsBlock(String)
    case overlapsProposal
}

/// Propuesta revisada, lista para mostrarse. Solo las válidas se pueden aplicar.
nonisolated struct ReviewedProposal: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let kind: BlockKind
    let startMinute: Int
    let endMinute: Int
    let reason: String
    let issue: ProposalIssue?

    var isValid: Bool { issue == nil }
}

/// Revisa las propuestas del asistente con las reglas de la agenda (D-030).
/// La IA sugiere; estas reglas deciden. Lógica pura.
nonisolated enum PlanProposalValidator {
    /// Tipos de bloque que el asistente puede usar para una tarea.
    static let taskKinds: Set<BlockKind> = [.work, .study, .personal, .exercise]

    static func review(
        _ proposals: [PlanProposal],
        tasksByRef: [String: TaskItem],
        blocks: [TimeBlock],
        window: ClosedRange<Int>,
        nowMinute: Int
    ) -> [ReviewedProposal] {
        var accepted: [ClosedRange<Int>] = []
        var scheduledRefs: Set<String> = []
        var reviewed: [ReviewedProposal] = []

        for (index, proposal) in proposals.enumerated() {
            var issue: ProposalIssue?
            let title: String
            let kind: BlockKind

            switch proposal.type {
            case .rest:
                title = String(localized: "Descanso")
                kind = .rest
            case .task:
                if let ref = proposal.ref, let task = tasksByRef[ref] {
                    title = blockTitle(for: task.title)
                    kind = proposal.kind.flatMap { taskKinds.contains($0) ? $0 : nil } ?? .study
                } else {
                    title = String(localized: "Tarea desconocida")
                    kind = .other
                    issue = .unknownTask
                }
            }

            if issue == nil {
                issue = timingIssue(
                    start: proposal.startMinute, end: proposal.endMinute,
                    window: window, nowMinute: nowMinute, blocks: blocks, accepted: accepted
                )
            }
            if issue == nil, proposal.type == .task, let ref = proposal.ref, scheduledRefs.contains(ref) {
                issue = .duplicateTask
            }
            if issue == nil {
                accepted.append(proposal.startMinute...proposal.endMinute)
                if proposal.type == .task, let ref = proposal.ref {
                    scheduledRefs.insert(ref)
                }
            }

            reviewed.append(ReviewedProposal(
                id: index, title: title, kind: kind,
                startMinute: proposal.startMinute, endMinute: proposal.endMinute,
                reason: proposal.reason, issue: issue
            ))
        }
        return reviewed
    }

    /// Reglas de horario. Se usan al revisar y otra vez justo antes de aplicar,
    /// por si la agenda cambió mientras tanto.
    static func timingIssue(
        start: Int,
        end: Int,
        window: ClosedRange<Int>,
        nowMinute: Int,
        blocks: [TimeBlock],
        accepted: [ClosedRange<Int>]
    ) -> ProposalIssue? {
        guard start >= 0, end <= MinuteOfDay.endOfDay, end - start >= TimeBlock.minimumMinutes else {
            return .invalidTime
        }
        guard start >= window.lowerBound, end <= window.upperBound else { return .outsideDay }
        guard start >= nowMinute else { return .inPast }
        if let block = blocks.first(where: { !$0.isDeleted && start < $0.endMinute && $0.startMinute < end }) {
            return .overlapsBlock(block.title)
        }
        // Rangos que solo se tocan (10:00–11:00 y 11:00–12:00) no se cruzan.
        if accepted.contains(where: { start < $0.upperBound && $0.lowerBound < end }) {
            return .overlapsProposal
        }
        return nil
    }

    /// Los títulos de bloque admiten como máximo 60 caracteres.
    static func blockTitle(for taskTitle: String) -> String {
        let trimmed = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > TimeBlock.maxTitleLength else { return trimmed }
        return String(trimmed.prefix(TimeBlock.maxTitleLength - 1)) + "…"
    }
}
