import SwiftUI

/// Sección de hábitos de la página Hoy: los que tocan hoy, marcables desde aquí.
/// El encabezado (con el contador) lo pone la página (D-036).
struct TodayHabitsCard: View {
    let viewModel: HabitsViewModel
    let onOpenHabits: () -> Void

    private let maxVisible = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if viewModel.isEmpty {
                Text("Crea un hábito pequeño y márcalo aquí cada día.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                Button("Ir a Hábitos", action: onOpenHabits)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("dashboard.openHabits")
            } else if viewModel.todayItems.isEmpty {
                Text("Hoy es día de descanso para tus hábitos.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            } else {
                ForEach(Array(viewModel.todayItems.prefix(maxVisible))) { item in
                    habitRow(item)
                }
                if viewModel.todayItems.count > maxVisible {
                    Button("Ver todos", action: onOpenHabits)
                        .buttonStyle(.borderless)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func habitRow(_ item: HabitOverview) -> some View {
        let isDone = item.progress.isCompletedToday
        return HStack(spacing: 12) {
            Button {
                viewModel.toggleToday(item.habit)
            } label: {
                DocumentCheckbox(isChecked: isDone, tint: .lifeHabits)
            }
            // Sin esto, tocar cualquier parte de la fila activaría todos los botones.
            .buttonStyle(.borderless)
            .accessibilityLabel(isDone ? "Desmarcar \(item.habit.name)" : "Marcar \(item.habit.name) como hecho")
            Image(systemName: item.habit.symbolName)
                .foregroundStyle(Color.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(item.habit.name)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? Color.secondary : Color.primary)
            Spacer(minLength: 0)
        }
    }
}
