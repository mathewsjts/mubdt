import SwiftUI

/// "Cooldown Ataque   [2,0] s ⇅": a number typed or stepped, clamped to its range. Steps below 1
/// show decimals ("0,05"), others whole numbers.
struct NumberRow: View {
    let title: String
    /// "s", "sqm", or empty.
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let help: String
    /// Fixed width of the unit, so rows with different units line up; nil to fit it.
    var unitWidth: CGFloat?

    var body: some View {
        let clamped = Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
        HStack(spacing: DS.Space.control) {
            Text(title)
            Spacer(minLength: DS.Space.control)
            TextField(title, value: clamped, format: step < 1 ? Format.secondsField : .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .font(.callout.monospaced())
                .frame(width: 52)
            Text(unit).foregroundStyle(.secondary).frame(width: unitWidth, alignment: .leading)
            Stepper(title, value: clamped, in: range, step: step)
                .labelsHidden()
        }
        .help(help)
    }
}
