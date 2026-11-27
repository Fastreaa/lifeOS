import SwiftUI

/// Mensaje breve que aparece arriba al completar algo (D-038).
struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

struct CelebrationToast: View {
    let celebration: Celebration

    var body: some View {
        Text(celebration.text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: Color.black.opacity(0.12), radius: 8, y: 4)
            .padding(.top, 8)
            .accessibilityAddTraits(.updatesFrequently)
    }
}
