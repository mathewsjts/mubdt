import SwiftUI
import MUBDTCore

/// A Hotkey typed as text ("2", "F1", "ctrl+r"), flagged in red when `Input.parseHotkey` can't
/// press it.
struct HotkeyField: View {
    @Binding var hotkey: String
    var prompt = "ex.: 2, F1"

    static let validKeysHelp = "Use 1–0, -, =, letras ou F1–F12, com ctrl+, shift+, alt+ ou cmd+ se quiser (ex.: ctrl+r)."

    private var isInvalid: Bool { !hotkey.isEmpty && Input.parseHotkey(hotkey) == nil }

    var body: some View {
        HStack(spacing: DS.Space.tight) {
            Image(systemName: "keyboard")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Hotkey", text: $hotkey, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
                .font(.callout.monospaced())
            if isInvalid {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                    .accessibilityLabel("Hotkey inválida")
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 22)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(isInvalid ? Color.red : Color.primary.opacity(0.16), lineWidth: isInvalid ? 1.5 : 1)
        )
        .help(isInvalid ? "Hotkey inválida. " + Self.validKeysHelp : "Tecla configurada na action bar do Tibia")
    }
}
