import SwiftUI
import MUBDTCore

/// A limit of a Regra de cura drawn over the meter.
struct MeterMark: Identifiable {
    let id: UUID
    /// 0…1
    let fraction: Double
    /// "Regra 2 · 50%"
    let help: String
}

/// "HP ▬▬▬▬▬░░ 78%": HP or Mana read live, or another percentage such as the Alvo's HP
/// ("Alvo ▬▬▬░░░ 45%"). Gray when the reading is old, "—" without one.
struct LiveMeter: View {
    enum Size {
        /// 6 pt, in the status panel.
        case compact
        /// 10 pt, in a module header, with the limits of the rules.
        case large
    }

    let label: String
    /// 0…1; nil without a reading.
    let value: Double?
    /// The fill for a value.
    let color: (Double) -> Color
    var stale = false
    var marks: [MeterMark] = []
    var size: Size = .compact
    /// Wider for a label longer than "HP" or "Mana".
    var labelWidth: CGFloat?

    init(bar: VitalsBar, value: Double?, stale: Bool = false, marks: [MeterMark] = [], size: Size = .compact) {
        self.init(label: bar.label, value: value, color: bar.meterColor, stale: stale, marks: marks, size: size)
    }

    init(label: String, value: Double?, color: @escaping (Double) -> Color, stale: Bool = false,
         marks: [MeterMark] = [], size: Size = .compact, labelWidth: CGFloat? = nil) {
        self.label = label
        self.value = value
        self.color = color
        self.stale = stale
        self.marks = marks
        self.size = size
        self.labelWidth = labelWidth
    }

    var body: some View {
        let large = size == .large
        HStack(spacing: large ? 10 : 8) {
            Text(label)
                .font((large ? Font.callout : .caption).weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: labelWidth ?? (large ? 40 : 34), alignment: .leading)
            MeterBar(fraction: value ?? 0, color: fill, height: large ? 10 : 6, marks: marks)
            Text(Format.percent(value))
                .font(large ? .title3.monospaced().weight(.semibold) : .caption.monospaced())
                .monospacedDigit()
                .foregroundStyle(stale || value == nil ? .secondary : .primary)
                .frame(width: large ? 54 : 34, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Format.percent(value))")
    }

    private var fill: Color {
        guard let value, !stale else { return DS.Palette.tertiary }
        return color(value)
    }
}

/// The meter's shape: a track, the fill and the marks. A Gauge has no marks, so it's drawn.
private struct MeterBar: View {
    let fraction: Double
    let color: Color
    let height: CGFloat
    let marks: [MeterMark]

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DS.Palette.meterTrack)
                Capsule().fill(color)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
                ForEach(marks) { mark in
                    Rectangle()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: 2, height: height + 6)
                        .clipShape(RoundedRectangle(cornerRadius: 1))
                        .offset(x: geo.size.width * min(max(mark.fraction, 0), 1) - 1)
                        .help(mark.help)
                }
            }
        }
        .frame(height: height)
    }
}
