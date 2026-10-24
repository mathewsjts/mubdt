import SwiftUI

extension View {
    /// A card on the window background: lists, the module's side cards, the status panel.
    /// - Parameter padded: false for a card whose rows run to its edges (a list).
    func card(padded: Bool = true) -> some View {
        padding(.vertical, padded ? DS.Space.card : 0)
            .padding(.horizontal, padded ? 14 : 0)
            .background(DS.Palette.content, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card))
            .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
    }

    /// A panel floating over the map (Ir para, andares, zoom, coordinates).
    func floatingPanel(padding: CGFloat = 6) -> some View {
        self.padding(padding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.panel).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }

    /// The small header of a list or sidebar group ("Waypoints", "Módulos").
    func groupLabelStyle() -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

/// A short code next to a label: a hotkey, a coordinate.
struct CodeChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.monospaced())
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(DS.Palette.fill, in: RoundedRectangle(cornerRadius: 4))
    }
}
