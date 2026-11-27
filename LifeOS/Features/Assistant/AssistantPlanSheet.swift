import SwiftUI

/// Propuestas del asistente para hoy. Solo se añaden a la agenda las que el
/// usuario deja marcadas y confirma (D-030).
struct AssistantPlanSheet: View {
    @Bindable var viewModel: AssistantViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                content
            }
            .navigationTitle("Plan sugerido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                if case .loaded = viewModel.planStatus {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Añadir (\(viewModel.selectedProposalIDs.count))") {
                            viewModel.applySelectedProposals()
                        }
                        .disabled(viewModel.selectedProposalIDs.isEmpty)
                        .accessibilityIdentifier("assistantPlan.apply")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.planStatus {
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Preparando propuestas para hoy…")
            }
        case .failed(let message):
            Section {
                Text(message)
                    .foregroundStyle(Color.orange)
                Button("Reintentar") {
                    Task { await viewModel.requestPlan() }
                }
            }
        case .applied(let added, let skipped):
            Section {
                Label(
                    added == 1
                        ? String(localized: "Se añadió 1 bloque a tu agenda de hoy.")
                        : String(localized: "Se añadieron \(added) bloques a tu agenda de hoy."),
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(Color.lifeAccent)
                if skipped > 0 {
                    Text("\(skipped) ya no cabían porque tu agenda cambió.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
            }
        case .loaded(let note, let items):
            if !note.isEmpty {
                Section {
                    Text(note)
                        .font(.subheadline)
                }
            }
            Section {
                if items.isEmpty {
                    Text("No hay propuestas: puede que tu día ya esté completo o que no haya tareas por programar.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                ForEach(items) { item in
                    ProposalRow(item: item, isSelected: viewModel.isSelected(item)) {
                        viewModel.toggle(item)
                    }
                }
            } header: {
                Text("Propuestas")
            } footer: {
                Text("Generado por IA: revisa cada propuesta. Solo se añaden a tu agenda las que dejes marcadas.")
            }
        }
    }
}

private struct ProposalRow: View {
    let item: ReviewedProposal
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(item.isValid ? Color.lifeAccent : Color.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(AssistantContextBuilder.clock(item.startMinute))–\(AssistantContextBuilder.clock(item.endMinute)) · \(item.title)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    Label {
                        Text(item.kind.label)
                    } icon: {
                        Image(systemName: item.kind.symbolName)
                    }
                    .font(.caption)
                    .foregroundStyle(item.kind.color)
                    if !item.reason.isEmpty {
                        Text(item.reason)
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    if let issue = item.issue {
                        Text(issue.message)
                            .font(.caption)
                            .foregroundStyle(Color.orange)
                    }
                }
            }
        }
        .disabled(!item.isValid)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(item.isValid ? Text("Toca para marcar o desmarcar") : Text(verbatim: ""))
    }

    private var symbol: String {
        guard item.isValid else { return "exclamationmark.triangle" }
        return isSelected ? "checkmark.circle.fill" : "circle"
    }
}

extension ProposalIssue {
    var message: String {
        switch self {
        case .unknownTask: String(localized: "No corresponde a ninguna de tus tareas pendientes.")
        case .duplicateTask: String(localized: "Esta tarea ya tiene otra propuesta.")
        case .invalidTime: String(localized: "El horario no es válido.")
        case .outsideDay: String(localized: "Queda fuera de tu horario del día.")
        case .inPast: String(localized: "Esa hora ya pasó.")
        case .overlapsBlock(let title): String(localized: "Se cruza con «\(title)».")
        case .overlapsProposal: String(localized: "Se cruza con otra propuesta.")
        }
    }
}
