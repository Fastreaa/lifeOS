import SwiftUI

/// Tarjeta del dashboard: resumen del día y acceso al plan sugerido.
struct TodayAssistantCard: View {
    @Bindable var viewModel: AssistantViewModel
    @State private var sheet: AssistantSheet?

    private enum AssistantSheet: String, Identifiable {
        case privacy
        case plan
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CardHeader(title: "Asistente", systemImage: "sparkles", tint: .lifeAccent)
                Spacer()
                Button {
                    sheet = .privacy
                } label: {
                    Image(systemName: "info.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Qué datos se comparten con el asistente")
                .accessibilityIdentifier("dashboard.assistantPrivacy")
            }

            content

            if viewModel.isAvailable {
                HStack(spacing: 10) {
                    Button {
                        Task { await viewModel.requestSummary() }
                    } label: {
                        Label(summaryButtonTitle, systemImage: "text.bubble")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lifeAccent)
                    .disabled(viewModel.isLoading)
                    .accessibilityIdentifier("dashboard.assistantSummary")

                    Button {
                        sheet = .plan
                        Task { await viewModel.requestPlan() }
                    } label: {
                        Label("Planificar", systemImage: "calendar.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.lifeAccent)
                    .disabled(viewModel.isPlanning)
                    .accessibilityIdentifier("dashboard.assistantPlan")
                }
            }
        }
        .padding(.vertical, 4)
        .sheet(item: $sheet, onDismiss: { viewModel.resetPlan() }) { sheet in
            switch sheet {
            case .privacy: AssistantPrivacyView(viewModel: viewModel)
            case .plan: AssistantPlanSheet(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.status {
        case .unavailable:
            Text("El asistente necesita una cuenta. Configúrala en Ajustes → Cuenta.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        case .idle:
            Text("Pide un resumen de tu día o un plan con horarios sugeridos.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                Text("Pensando en tu día…")
                    .font(.subheadline)
            }
        case .loaded(let summary):
            Text(summary.text)
                .font(.subheadline)
                .textSelection(.enabled)
            Text(footnote(for: summary))
                .font(.caption2)
                .foregroundStyle(Color.secondary)
        case .failed(let message):
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.orange)
        }
    }

    private var summaryButtonTitle: LocalizedStringKey {
        if case .loaded = viewModel.status { return "Actualizar" }
        return "Resumir"
    }

    private func footnote(for summary: AssistantSummary) -> String {
        let base = String(localized: "Generado por IA: puede equivocarse. No es consejo médico.")
        guard let remaining = summary.remainingToday else { return base }
        return base + " " + String(localized: "Consultas restantes hoy: \(remaining).")
    }
}
