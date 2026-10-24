import SwiftUI
import MUBDTCore

/// "●●●○○ 3/5": the Monk's Harmonia as the client shows it, orange dots full from the left.
/// All gray and "—" without a reading.
struct HarmonyDots: View {
    /// 0…5; nil without a reading.
    let value: Int?
    var size = LiveMeter.Size.compact

    var body: some View {
        let large = size == .large
        HStack(spacing: large ? 10 : 8) {
            HStack(spacing: large ? 5 : 3) {
                ForEach(0..<HarmonyReader.dots, id: \.self) { i in
                    Circle()
                        .fill(fill(i))
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                        .frame(width: large ? 12 : 8, height: large ? 12 : 8)
                }
            }
            Text(value.map { "\($0)/\(HarmonyReader.dots)" } ?? "—")
                .font(large ? .title3.monospaced().weight(.semibold) : .caption.monospaced())
                .monospacedDigit()
                .foregroundStyle(value == nil ? .secondary : .primary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Harmonia \(value.map { "\($0) de \(HarmonyReader.dots)" } ?? "sem leitura")")
    }

    private func fill(_ i: Int) -> Color {
        guard let value else { return DS.Palette.meterTrack }
        return i < value ? DS.Palette.harmony : DS.Palette.meterTrack
    }
}
