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

/// "HP ▬▬▬▬▬░░ 78%": HP or Mana read live. Gray when the reading is old, "—" without one.
struct LiveMeter: View {
    enum Size {
        /// 6 pt, in the status panel.
        case compact
        /// 10 pt, in a module header, with the limits of the rules.
        case large
    }

    let bar: VitalsBar
    /// 0…1; nil without a reading.
    let value: Double?
    var stale = false
    var marks: [MeterMark] = []
    var size: Size = .compact

    var body: some View {
        let large = size == .large
        HStack(spacing: large ? 10 : 8) {
            Text(bar.label)
                .font((large ? Font.callout : .caption).weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: large ? 40 : 34, alignment: .leading)
            MeterBar(fraction: value ?? 0, color: fill, height: large ? 10 : 6, marks: marks)
            Text(Format.percent(value))
                .font(large ? .title3.monospaced().weight(.semibold) : .caption.monospaced())
                .monospacedDigit()
                .foregroundStyle(stale || value == nil ? .secondary : .primary)
                .frame(width: large ? 54 : 34, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(bar.label) \(Format.percent(value))")
    }

    private var fill: Color {
        guard let value, !stale else { return DS.Palette.tertiary }
        return bar.meterColor(value)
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
