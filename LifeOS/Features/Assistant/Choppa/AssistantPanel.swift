import SwiftUI

/// Panel de Choppa: conversación, resumen del día y plan sugerido.
struct AssistantPanel: View {
    @Bindable var viewModel: AssistantViewModel
    let chat: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: PanelSheet?

    private enum PanelSheet: String, Identifiable {
        case privacy
        case plan
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                header

                Section {
                    NavigationLink {
                        ChatView(viewModel: chat)
                    } label: {
                        Label("Conversar con \(AssistantPersona.name)", systemImage: "bubble.left.and.text.bubble.right")
                    }
                    .disabled(!chat.isAvailable)
                    .accessibilityIdentifier("choppa.chat")
                } footer: {
                    Text("Pídele que cree tareas, organice tu agenda, marque hábitos o registre tu check-in. Nada se aplica sin tu confirmación.")
                }

                Section {
                    summaryContent
                    Button {
                        Task { await viewModel.requestSummary() }
                    } label: {
                        Label(summaryButtonTitle, systemImage: "text.bubble")
                    }
                    .disabled(viewModel.isLoading)
                    .accessibilityIdentifier("choppa.summary")
                } header: {
                    Text("Tu día")
                }

                Section {
                    Button {
                        sheet = .plan
                        Task { await viewModel.requestPlan() }
                    } label: {
                        Label("Planificar mi día", systemImage: "calendar.badge.plus")
                    }
                    .disabled(viewModel.isPlanning)
                    .accessibilityIdentifier("choppa.plan")
                } header: {
                    Text("Plan")
                } footer: {
                    Text("\(AssistantPersona.name) propone horarios para tus tareas de hoy. Tú decides cuáles se añaden a tu agenda.")
                }

            }
            .navigationTitle(AssistantPersona.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        sheet = .privacy
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("Qué datos se comparten")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
            .sheet(item: $sheet, onDismiss: { viewModel.resetPlan() }) { sheet in
                switch sheet {
                case .privacy: AssistantPrivacyView(viewModel: viewModel)
                case .plan: AssistantPlanSheet(viewModel: viewModel)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: 14) {
            LightSpiritView(mood: viewModel.spiritMood, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .font(.headline)
                Text("Generado por IA: puede equivocarse. No es consejo médico.")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
        }
        .listRowBackground(Color.clear)
    }

    private var greeting: String {
        switch viewModel.spiritMood {
        case .thinking: String(localized: "Dame un momento…")
        case .sleepy: String(localized: "Es tarde, pero aquí estoy.")
        case .happy: String(localized: "¡Listo!")
        case .calm: String(localized: "Hola, soy \(AssistantPersona.name). ¿Te ayudo con tu día?")
        }
    }

    @ViewBuilder
    private var summaryContent: some View {
        switch viewModel.status {
        case .unavailable:
            Text("\(AssistantPersona.name) necesita una cuenta. Configúrala en Ajustes → Cuenta.")
                .foregroundStyle(Color.secondary)
        case .idle:
            Text("Pide un resumen de tu día con sugerencias para organizarlo.")
                .foregroundStyle(Color.secondary)
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                Text("Pensando en tu día…")
            }
        case .loaded(let summary):
            // Sin selección de texto: dentro de una lista puede impedir que el
            // texto crezca y lo corta (03.4).
            Text(summary.text)
                .fixedSize(horizontal: false, vertical: true)
            if let remaining = summary.remainingToday {
                Text("Consultas restantes hoy: \(remaining).")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
        case .failed(let message):
            Text(message)
                .foregroundStyle(Color.orange)
        }
    }

    private var summaryButtonTitle: LocalizedStringKey {
        if case .loaded = viewModel.status { return "Actualizar resumen" }
        return "Resumir mi día"
    }
}
