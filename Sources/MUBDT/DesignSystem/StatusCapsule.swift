import SwiftUI

/// "● Andando": a module's state, in the status panel, the module header and the toolbar.
struct StatusCapsule: View {
    let status: ModuleStatus

    var body: some View {
        HStack(spacing: 5) {
            StatusDot(tone: status.tone, size: 6)
            Text(status.text)
                .lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(status.tone.text)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .background(status.tone.background, in: Capsule())
    }
}

/// The dot of a status, alone: at the end of a sidebar row, in the compact toolbar status.
struct StatusDot: View {
    let tone: Tone
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(tone.color)
            .frame(width: size, height: size)
    }
}

/// "⌖ ATUAL": the waypoint the Cavebot is walking to. White on a selected row.
struct CurrentCapsule: View {
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let selected = prominence == .increased
        Label("ATUAL", systemImage: "location.fill")
            .labelStyle(.titleAndIcon)
            .font(.caption2.bold())
            .foregroundStyle(selected ? Color.white : DS.Palette.okText)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(selected ? Color.white.opacity(0.25) : Color.green.opacity(0.12), in: Capsule())
    }
}
