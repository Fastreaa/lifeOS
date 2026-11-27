import SwiftUI

/// Explica qué datos se envían al asistente y permite compartir el bienestar.
struct AssistantPrivacyView: View {
    @Bindable var viewModel: AssistantViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Se comparte al pedir un resumen, un plan o al conversar") {
                    Label("Tareas pendientes: título, prioridad y duración", systemImage: "checklist")
                    Label("Bloques de la agenda de hoy y tu horario", systemImage: "calendar")
                    Label("Hábitos de hoy: cuáles tocan y cuáles hiciste", systemImage: "repeat")
                    Label("En el chat, lo que escribas y los últimos mensajes", systemImage: "bubble.left.and.text.bubble.right")
                }

                Section {
                    Toggle("Compartir energía, ánimo y estrés", isOn: $viewModel.includeWellness)
                        .accessibilityIdentifier("assistant.includeWellness")
                } footer: {
                    Text("Solo los tres números del check-in de hoy, para adaptar el plan a cómo estás.")
                }

                Section {
                    Label("Tus notas, de tareas o del check-in", systemImage: "lock.fill")
                } header: {
                    Text("Nunca se comparte")
                }

                Section {
                    Text("Los datos viajan a una función de tu cuenta de Supabase, que consulta la IA (Claude) y no guarda el contenido. Hay un límite de 50 consultas al día, sumando resúmenes, planes y mensajes del chat. La conversación se guarda solo en este iPhone. Las respuestas son sugerencias: pueden equivocarse y no son consejo médico. Nada se añade a tu agenda sin tu confirmación.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
            }
            .navigationTitle("Asistente y privacidad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}
