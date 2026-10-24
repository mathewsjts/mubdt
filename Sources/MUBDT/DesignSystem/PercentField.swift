import SwiftUI

/// "[ 25] %": a percentage typed in a rule. The optional one ("Mana mínima") shows "—" while
/// empty, which means no minimum.
struct PercentField: View {
    private enum Value {
        case required(Binding<Double>)
        case optional(Binding<Double?>)
    }

    let title: String
    private let value: Value

    init(_ title: String, value: Binding<Double>) {
        self.title = title
        self.value = .required(value)
    }

    /// Empty field: no minimum.
    init(_ title: String, value: Binding<Double?>) {
        self.title = title
        self.value = .optional(value)
    }

    private static let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))

    var body: some View {
        HStack(spacing: DS.Space.tight) {
            switch value {
            case let .required(value):
                field(TextField(title, value: value, format: Self.format))
            case let .optional(value):
                field(TextField(title, value: value, format: Self.format, prompt: Text("—")))
            }
            Text("%").foregroundStyle(.secondary)
        }
        .help(isOptional ? "Opcional: a regra só dispara com pelo menos essa Mana. Vazio = sem mínimo." : "")
    }

    private var isOptional: Bool {
        if case .optional = value { true } else { false }
    }

    private func field(_ field: TextField<Text>) -> some View {
        field
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 52)
    }
}
