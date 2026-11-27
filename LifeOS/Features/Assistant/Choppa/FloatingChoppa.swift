import SwiftUI

/// Choppa flotando sobre toda la app. Se arrastra a cualquier esquina, la
/// recuerda y al tocarlo abre su panel (D-032).
struct FloatingChoppa: View {
    @Bindable var viewModel: AssistantViewModel
    let chat: ChatViewModel
    /// Lo comparte la pantalla Hoy para abrir el panel desde sus acciones rápidas.
    @Binding var isShowingPanel: Bool

    @AppStorage(ChoppaSettings.isVisibleKey) private var isVisible = true
    @AppStorage(ChoppaSettings.cornerKey) private var cornerName = SpiritCorner.bottomTrailing.rawValue
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false

    private let avatarSize: CGFloat = 60

    var body: some View {
        GeometryReader { geometry in
            // Sin cuenta configurada (o en pruebas de interfaz) no aparece.
            if isVisible && viewModel.isAvailable {
                let corner = SpiritCorner(rawValue: cornerName) ?? .bottomTrailing
                let base = corner.point(in: geometry.size, avatarSize: avatarSize)

                LightSpiritView(mood: viewModel.spiritMood, size: avatarSize)
                    .contentShape(Circle().inset(by: avatarSize * 0.1))
                    .scaleEffect(isDragging ? 1.12 : 1)
                    .position(x: base.x + dragOffset.width, y: base.y + dragOffset.height)
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { value in
                                isDragging = true
                                dragOffset = value.translation
                            }
                            .onEnded { value in
                                let end = CGPoint(x: base.x + value.translation.width,
                                                  y: base.y + value.translation.height)
                                let nearest = SpiritCorner.nearest(to: end, in: geometry.size, avatarSize: avatarSize)
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                                    cornerName = nearest.rawValue
                                    dragOffset = .zero
                                    isDragging = false
                                }
                            }
                    )
                    .onTapGesture { isShowingPanel = true }
                    .accessibilityElement()
                    .accessibilityLabel("\(AssistantPersona.name), tu asistente")
                    .accessibilityHint("Abre el asistente")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { isShowingPanel = true }
                    .accessibilityIdentifier("choppa.avatar")
                    .transition(.scale.combined(with: .opacity))
            }
        }
        // Si aparece el teclado, Choppa se queda en su sitio.
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $isShowingPanel, onDismiss: { viewModel.resetPlan() }) {
            AssistantPanel(viewModel: viewModel, chat: chat)
        }
    }
}

/// Sección de Ajustes para mostrar u ocultar a Choppa.
struct ChoppaSettingsSection: View {
    @AppStorage(ChoppaSettings.isVisibleKey) private var isVisible = true

    var body: some View {
        Section {
            Toggle("Mostrar a \(AssistantPersona.name)", isOn: $isVisible)
                .accessibilityIdentifier("settings.choppaVisible")
        } header: {
            Text("Asistente")
        } footer: {
            Text("\(AssistantPersona.name) flota en una esquina de la app. Arrástralo para cambiarlo de lugar y tócalo para abrir el asistente.")
        }
    }
}
