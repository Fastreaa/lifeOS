import SwiftUI

/// Sección de bienestar de la página Hoy: el check-in de hoy o la invitación a
/// hacerlo. El encabezado (con "Editar") lo pone la página (D-036).
struct TodayWellnessCard: View {
    let viewModel: WellnessViewModel
    let onCheckIn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let checkIn = viewModel.todayCheckIn {
                CheckInSummaryView(checkIn: checkIn)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("dashboard.wellnessSummary")
            } else {
                Text("¿Cómo te sientes hoy? Registrarlo toma unos segundos.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                Button(action: onCheckIn) {
                    Label("Registrar check-in", systemImage: "plus")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .tint(Color.lifeWellness)
                .accessibilityIdentifier("dashboard.checkIn")
            }
        }
        .padding(.vertical, 4)
    }
}
