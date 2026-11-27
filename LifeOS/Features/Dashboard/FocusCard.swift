import SwiftUI

/// "Ahora toca": una sola cosa, la más importante en este momento, con un
/// botón grande para hacerla (D-038).
struct FocusCard: View {
    let item: FocusItem
    let primaryTitle: LocalizedStringResource
    let onPrimary: () -> Void
    var secondaryTitle: LocalizedStringResource? = nil
    var onSecondary: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("AHORA TOCA")
                        .font(.caption.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(tint.opacity(0.15)))
                    .symbolEffect(.bounce, value: title)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 12) {
                Button(action: onPrimary) {
                    Text(primaryTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(tint)
                .accessibilityIdentifier("dashboard.focus.primary")

                if let secondaryTitle, let onSecondary {
                    Button(action: onSecondary) {
                        Text(secondaryTitle)
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(tint)
                }
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(
            LinearGradient(colors: [tint.opacity(0.18), tint.opacity(0.04)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color(.secondarySystemGroupedBackground))
        )
        .animation(.default, value: title)
    }

    // MARK: - Contenido

    private var title: String {
        switch item {
        case .currentBlock(let block), .nextBlock(let block, _): block.title
        case .checkIn: String(localized: "¿Cómo te fue hoy?")
        case .task(let task, _): task.title
        case .habit(let overview): overview.habit.name
        case .allDone: String(localized: "Todo en orden")
        }
    }

    private var subtitle: String {
        switch item {
        case .currentBlock(let block):
            String(localized: "Estás en este bloque, hasta las \(AgendaFormat.time(block.endMinute, on: block.day))")
        case .nextBlock(let block, let minutes):
            String(localized: "Empieza en \(minutes) min, a las \(AgendaFormat.time(block.startMinute, on: block.day))")
        case .checkIn:
            String(localized: "Registra tu check-in en unos segundos.")
        case .task(_, .carriedOver):
            String(localized: "Quedó pendiente de antes. Sin prisa, cuando puedas.")
        case .task(_, .dueToday):
            String(localized: "Vence hoy.")
        case .task(_, .important):
            String(localized: "Es de prioridad alta.")
        case .task(_, .next):
            String(localized: "Es lo siguiente en tu lista.")
        case .habit:
            String(localized: "Un hábito de hoy. Un paso pequeño también cuenta.")
        case .allDone:
            String(localized: "No hay nada urgente. Disfruta tu tiempo 🌱")
        }
    }

    private var symbol: String {
        switch item {
        case .currentBlock(let block), .nextBlock(let block, _): block.kind.symbolName
        case .checkIn: "heart.text.square"
        case .task: "checklist"
        case .habit(let overview): overview.habit.symbolName
        case .allDone: "sparkles"
        }
    }

    private var tint: Color {
        switch item {
        case .currentBlock(let block), .nextBlock(let block, _): block.kind.color
        case .checkIn: .lifeWellness
        case .task: .lifeTasks
        case .habit: .lifeHabits
        case .allDone: .lifeAccent
        }
    }
}
