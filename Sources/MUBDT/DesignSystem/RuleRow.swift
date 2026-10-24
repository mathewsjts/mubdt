import SwiftUI
import MUBDTCore

/// One rule: "≡ (2) ☑ [its fields] ● Disparou 🗑". The fields fade while it's off.
struct RuleRow<Rule: HotkeyRule, Fields: View>: View {
    let number: Int
    @Binding var rule: Rule
    var fired = false
    let remove: () -> Void
    @ViewBuilder let fields: (Binding<Rule>) -> Fields

    var body: some View {
        HStack(spacing: RuleColumns.spacing) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(DS.Palette.tertiary)
                .frame(width: RuleColumns.handle)
                .help("Arraste para mudar a prioridade")
            Text("\(number)")
                .font(.caption.monospaced().bold())
                .frame(width: 22, height: 22)
                .background(DS.Palette.fill, in: Circle())
                .frame(width: RuleColumns.priority, alignment: .leading)
                .opacity(fieldOpacity)
            Toggle("Ativa", isOn: $rule.enabled)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .frame(width: RuleColumns.enabled, alignment: .leading)
            Group { fields($rule) }
                .opacity(fieldOpacity)
            RuleStateLabel(rule: rule, fired: fired)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: remove) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .frame(width: RuleColumns.remove)
                .help("Remover regra")
                .accessibilityLabel("Remover regra")
        }
        .frame(minHeight: 32)
    }

    private var fieldOpacity: Double { rule.enabled ? 1 : 0.45 }
}

/// What's wrong with a rule, or that it just fired: "Hotkey inválida", "Desativada", "● Disparou".
/// Nothing for a rule that is fine and waiting.
struct RuleStateLabel<Rule: HotkeyRule>: View {
    let rule: Rule
    var fired = false

    var body: some View {
        if rule.hotkey.isEmpty {
            Text("Sem hotkey").font(.caption.weight(.semibold)).foregroundStyle(DS.Palette.failText)
        } else if !rule.hasValidHotkey {
            Text("Hotkey inválida").font(.caption.weight(.semibold)).foregroundStyle(DS.Palette.failText)
                .help("Esta regra nunca dispara. " + HotkeyField.validKeysHelp)
        } else if !rule.enabled {
            Text("Desativada").font(.caption).foregroundStyle(.secondary)
        } else if fired {
            Text("● Disparou").font(.caption.weight(.semibold)).foregroundStyle(DS.Palette.okText)
        }
    }
}
