import SwiftUI

/// Una acción rápida de la pantalla Hoy.
struct QuickAction: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let systemImage: String
    let tint: Color
    let action: () -> Void
}

/// Fila de botones redondos bajo el saludo para crear cualquier cosa con un
/// toque (D-038).
struct QuickActionsRow: View {
    let actions: [QuickAction]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(actions) { action in
                Button(action: action.action) {
                    VStack(spacing: 6) {
                        Image(systemName: action.systemImage)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(action.tint)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(action.tint.opacity(0.15)))
                        Text(action.title)
                            .font(.caption)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(QuickActionButtonStyle())
                .accessibilityIdentifier("dashboard.quick.\(action.id)")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Se encoge un poco al pulsarlo, como un botón físico.
private struct QuickActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
