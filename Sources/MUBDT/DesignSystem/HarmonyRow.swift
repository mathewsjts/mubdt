import SwiftUI

/// "Harmonia ●●●○○ 3/5": the label and the dots. Large in a module header, lined up with the
/// `LiveMeter`s above it; compact in the status panel, with the dots on the right.
struct HarmonyRow: View {
    /// 0…5; nil without a reading.
    let value: Int?
    var size = LiveMeter.Size.compact
    /// The width of the label of the meters it lines up with (large only).
    var labelWidth: CGFloat = 40

    var body: some View {
        if size == .large {
            HStack(spacing: 10) {
                label.frame(width: labelWidth, alignment: .leading)
                HarmonyDots(value: value, size: .large)
                Spacer(minLength: 0)
            }
        } else {
            HStack(spacing: 8) {
                label
                Spacer(minLength: 0)
                HarmonyDots(value: value)
            }
        }
    }

    private var label: some View {
        Text("Harmonia")
            .font((size == .large ? Font.callout : .caption).weight(.semibold))
            .foregroundStyle(.secondary)
    }
}
