import SwiftUI
import MUBDTCore

/// The Healer tab: on/off, HP and Mana read live, status, timings and the Regras de cura.
struct HealerView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            controls
            Divider()
            timings
            Divider()
            HStack {
                Text("Regras de cura").font(.headline)
                Spacer()
                Button { state.addCureRule() } label: { Label("Adicionar regra", systemImage: "plus") }
            }
            Text("Em cada leitura, a primeira regra ativa que casa dispara, uma por Canal: uma magia e uma poção podem sair juntas, cada uma respeitando o seu cooldown. Arraste uma regra para mudar a prioridade.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label("Hotkeys numéricas (1, 2, …, -, =) só funcionam com o Chat Off: com o chat ligado, o Tibia escreve a tecla no chat.", systemImage: "exclamationmark.bubble")
                .font(.callout)
                .foregroundStyle(.orange)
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
            Text("⌃⌥H liga/desliga o Healer de qualquer lugar")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Cooldown of each Canal and how often the bars are read, in seconds.
    private var timings: some View {
        HStack(spacing: 20) {
            secondsField("Cooldown Magia", value: $state.config.healer.spellCooldown, help: "Tempo mínimo entre duas magias")
            secondsField("Cooldown Poção", value: $state.config.healer.potionCooldown, help: "Tempo mínimo entre duas poções")
            secondsField("Intervalo de leitura", value: $state.config.healer.interval, help: "De quanto em quanto tempo o Healer lê HP e Mana (mínimo 0,05 s)")
            Spacer()
        }
        .font(.callout)
        .textFieldStyle(.roundedBorder)
    }

    private func secondsField(_ title: String, value: Binding<Double>, help: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            TextField(title, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = max(0, $0) }),
                      format: .number.precision(.fractionLength(0...2)))
                .labelsHidden()
                .frame(width: 56)
            Text("s").foregroundStyle(.secondary)
        }
        .help(help)
    }

    private var rules: some View {
        List {
            ForEach(Array(state.config.healer.rules.enumerated()), id: \.element.id) { i, rule in
                CureRuleRow(number: i + 1, rule: binding(for: rule.id)) { state.removeCureRule(rule.id) }
            }
            .onMove { state.config.healer.moveRules(fromOffsets: $0, toOffset: $1) }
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
    private func binding(for id: UUID) -> Binding<CureRule> {
        Binding(
            get: { state.config.healer.rules.first { $0.id == id } ?? CureRule() },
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
struct CureRuleRow: View {
    let number: Int
    @Binding var rule: CureRule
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
                ForEach(CureRule.Resource.allCases, id: \.self) { Text($0.label).tag($0) }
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
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .opacity(rule.hasValidHotkey ? 0 : 1)
                .help("Hotkey inválida: esta regra nunca dispara. Use 1–0, -, =, letras ou F1–F12, com ctrl+, shift+, alt+ ou cmd+ se quiser.")
                .accessibilityHidden(rule.hasValidHotkey)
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
