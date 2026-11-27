import SwiftUI

// Estilo de documento de LifeOS (D-036): páginas con título grande en
// tipografía serif, secciones con emoji y listas limpias en lugar de tarjetas.

extension Font {
    /// Tipografía de documento (serif del sistema) que respeta el tamaño de
    /// texto elegido por el usuario.
    static func page(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

/// Título de página: grande, en serif, con un subtítulo opcional.
struct PageTitle: View {
    let title: Text
    var subtitle: Text? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .font(.page(.largeTitle, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                subtitle
                    .font(.page(.title3))
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// Encabezado de sección dentro de una página: emoji, título serif y, si se
/// quiere, algo a la derecha (un contador o un botón).
struct PageSectionHeader<Trailing: View>: View {
    let title: LocalizedStringResource
    let emoji: String
    let trailing: Trailing

    init(_ title: LocalizedStringResource, emoji: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.emoji = emoji
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: emoji)
                .font(.title3)
                .accessibilityHidden(true)
            Text(title)
                .font(.page(.title2, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
        .padding(.top, 18)
        .padding(.bottom, 2)
    }
}

extension PageSectionHeader where Trailing == EmptyView {
    init(_ title: LocalizedStringResource, emoji: String) {
        self.init(title, emoji: emoji) { EmptyView() }
    }
}

/// Casilla cuadrada de documento.
struct DocumentCheckbox: View {
    let isChecked: Bool
    var tint: Color = .lifeAccent

    var body: some View {
        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
            .font(.title3)
            .foregroundStyle(isChecked ? tint : Color.secondary)
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Fila discreta para añadir algo: "+ Nueva tarea".
struct AddRowButton: View {
    let title: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "plus")
            }
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
        }
        .buttonStyle(.borderless)
    }
}

extension View {
    /// Fila de página: sin separadores ni fondo, como en un documento.
    func pageRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
