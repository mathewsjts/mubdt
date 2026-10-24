import SwiftUI
import MUBDTCore

/// The Healer tab: on/off, HP and Mana read live, status and the Regras de cura.
struct HealerView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            controls
            Divider()
            HStack {
                Text("Regras de cura").font(.headline)
                Spacer()
                Button { state.addHealRule() } label: { Label("Adicionar regra", systemImage: "plus") }
            }
            Text("Em cada leitura, a primeira regra ativa que casa dispara, uma por Canal: uma magia e uma poção podem sair juntas, cada uma respeitando o seu cooldown.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            rules
        }
        .padding(12)
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 24) {
            if state.healerOn {
                Button(role: .destructive) { state.stopHealer() } label: { Label("Desligar Healer", systemImage: "stop.fill") }
                    .controlSize(.large)
            } else {
                Button { state.startHealer() } label: { Label("Ligar Healer", systemImage: "cross.case.fill") }
                    .controlSize(.large)
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                GridRow {
                    Text("HP").foregroundStyle(.secondary)
                    Text(Self.percent(state.healerStatus.hp)).font(.system(.body, design: .monospaced))
                }
                GridRow {
                    Text("Mana").foregroundStyle(.secondary)
                    Text(Self.percent(state.healerStatus.mana)).font(.system(.body, design: .monospaced))
                }
                GridRow {
                    Text("Status").foregroundStyle(.secondary)
                    Text(state.healerOn ? state.healerStatus.message : "Desligado").lineLimit(2)
                }
            }
            .font(.callout)
            Spacer()
        }
    }

    private var rules: some View {
        List {
            ForEach(Array(state.config.healer.rules.enumerated()), id: \.element.id) { i, rule in
                HealRuleRow(number: i + 1, rule: binding(for: rule.id)) { state.removeHealRule(rule.id) }
            }
        }
        .overlay {
            if state.config.healer.rules.isEmpty {
                Text("Sem regras. Adicione uma para o Healer apertar a hotkey de uma magia ou poção.")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }

    /// Looks the rule up by id, so a row being removed never reads a stale index.
    private func binding(for id: UUID) -> Binding<HealRule> {
        Binding(
            get: { state.config.healer.rules.first { $0.id == id } ?? HealRule() },
            set: { new in
                guard let i = state.config.healer.rules.firstIndex(where: { $0.id == id }) else { return }
                state.config.healer.rules[i] = new
            }
        )
    }

    private static func percent(_ fraction: Double?) -> String {
        fraction.map { String(format: "%.1f%%", $0 * 100) } ?? "—"
    }
}

/// One Regra de cura: "if HP below 60% (and Mana at least 10%), press 2 — Magia".
struct HealRuleRow: View {
    let number: Int
    @Binding var rule: HealRule
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)")
                .font(.system(.caption, design: .monospaced))
                .frame(width: 22, alignment: .trailing)
                .foregroundStyle(.secondary)
            Toggle("Ativa", isOn: $rule.enabled)
                .labelsHidden()
                .help("Ativa")
            Picker("Recurso", selection: $rule.resource) {
                ForEach(HealRule.Resource.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .frame(width: 80)
            Text("abaixo de")
            TextField("%", value: $rule.below, format: .number)
                .frame(width: 48)
            Text("%")
            Toggle("Mana mín.", isOn: Binding(get: { rule.minMana != nil }, set: { rule.minMana = $0 ? (rule.minMana ?? 10) : nil }))
            TextField("%", value: Binding(get: { rule.minMana ?? 0 }, set: { rule.minMana = $0 }), format: .number)
                .frame(width: 48)
                .disabled(rule.minMana == nil)
            Text("%")
            Text("hotkey")
            TextField("ex: 2, F1", text: $rule.hotkey)
                .frame(width: 70)
            Picker("Canal", selection: $rule.channel) {
                ForEach(HealChannel.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .frame(width: 90)
            Spacer()
            Button(role: .destructive, action: remove) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Remover regra")
        }
        .textFieldStyle(.roundedBorder)
        .opacity(rule.enabled ? 1 : 0.55)
    }
}
