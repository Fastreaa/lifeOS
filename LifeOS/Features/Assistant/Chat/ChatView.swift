import SwiftUI

/// Conversación con Choppa (D-035). Las acciones que propone aparecen como
/// tarjetas: nada se aplica sin que el usuario pulse "Aplicar".
struct ChatView: View {
    @Bindable var viewModel: ChatViewModel
    @FocusState private var isInputFocused: Bool
    @State private var isConfirmingClear = false

    private static let suggestions = [
        "¿Cómo se ve mi día?",
        "Crea una tarea para estudiar 1 hora",
        "Organiza mi tarde",
        "¿Cómo funcionan los proyectos?"
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    privacyNote

                    if viewModel.messages.isEmpty {
                        emptyState
                    }

                    ForEach(viewModel.messages) { message in
                        ChatBubble(message: message, viewModel: viewModel)
                            .id(message.id)
                    }

                    if viewModel.isSending {
                        HStack(spacing: 8) {
                            LightSpiritView(mood: .thinking, size: 22)
                            Text("\(AssistantPersona.name) está pensando…")
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary)
                        }
                        .id("typing")
                    }

                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(Color.orange)
                            .id("error")
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.count) {
                scrollToBottom(proxy)
            }
            .onChange(of: viewModel.isSending) {
                scrollToBottom(proxy)
            }
            .onAppear {
                viewModel.load()
                scrollToBottom(proxy, animated: false)
            }
        }
        .safeAreaInset(edge: .bottom) {
            inputBar
        }
        .navigationTitle("Conversar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !viewModel.messages.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Borrar conversación", systemImage: "trash", role: .destructive) {
                            isConfirmingClear = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Más opciones")
                }
            }
        }
        .confirmationDialog("¿Borrar la conversación?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) { viewModel.clear() }
        } message: {
            Text("Se borra de este iPhone. Las tareas o bloques que ya aplicaste no cambian.")
        }
    }

    private var privacyNote: some View {
        Label {
            Text("Lo que escribas se envía a la IA junto con el resumen de tu día (nunca tus notas). La conversación se guarda solo en este iPhone.")
        } icon: {
            Image(systemName: "lock.shield")
        }
        .font(.caption)
        .foregroundStyle(Color.secondary)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LightSpiritView(mood: .happy, size: 40)
                Text("¡Hola! Soy \(AssistantPersona.name). Pregúntame por tu día o pídeme que te ayude a organizarlo.")
                    .font(.subheadline)
            }
            ForEach(Self.suggestions, id: \.self) { suggestion in
                Button {
                    viewModel.draft = suggestion
                    Task { await viewModel.send() }
                } label: {
                    Text(suggestion)
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.lifeAccent.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lifeAccent)
            }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Escribe a \(AssistantPersona.name)…", text: $viewModel.draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemBackground)))
                .accessibilityIdentifier("chat.input")
            Button {
                Task { await viewModel.send() }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
            }
            .disabled(!viewModel.canSend)
            .tint(Color.lifeAccent)
            .accessibilityLabel("Enviar")
            .accessibilityIdentifier("chat.send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        let target: AnyHashable? = viewModel.isSending
            ? AnyHashable("typing")
            : viewModel.messages.last.map { AnyHashable($0.id) }
        guard let target else { return }
        if animated {
            withAnimation { proxy.scrollTo(target, anchor: .bottom) }
        } else {
            proxy.scrollTo(target, anchor: .bottom)
        }
    }
}

private struct ChatBubble: View {
    let message: ChatMessage
    let viewModel: ChatViewModel

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .foregroundStyle(Color.white)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.lifeAccent))
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                LightSpiritView(mood: .calm, size: 22)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 8) {
                    Text(message.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemBackground)))
                    ForEach(message.actions) { item in
                        ActionCard(item: item) {
                            viewModel.apply(item, in: message)
                        } onDismiss: {
                            viewModel.dismiss(item, in: message)
                        }
                    }
                }
                Spacer(minLength: 24)
            }
        }
    }
}

private struct ActionCard: View {
    let item: ChatActionItem
    let onApply: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(item.action.title, systemImage: item.action.symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lifeAccent)
            Text(item.action.detail)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            switch item.state {
            case .pending:
                HStack(spacing: 10) {
                    Button("Aplicar", action: onApply)
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lifeAccent)
                    Button("Descartar", action: onDismiss)
                        .buttonStyle(.bordered)
                }
                .controlSize(.small)
            case .applied:
                Label("Hecho", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lifeAccent)
            case .dismissed:
                Text("Descartada")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            case .failed(let reason):
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(Color.orange)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.lifeAccent.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}
