import SwiftUI
import MUBDTCore

/// The Healer: header with on/off and the meters, the Regras de cura on the left, timings and
/// the last hotkeys pressed on the right.
struct HealerView: View {
    @ObservedObject var state: AppState

    /// Below this content width the right column drops under the rules.
    private static let twoColumnWidth: CGFloat = 1076

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(module: .healer, status: state.healerModuleStatus, isOn: state.healerBinding,
                         caption: "⌃⌥H · abre desligado") {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VitalsMeters(vitals: state.vitalsDisplay(at: context.date), size: .large, marks: marks)
                }
            }
            GeometryReader { geo in
                VStack(alignment: .leading, spacing: DS.Space.content) {
                    notice
                    if geo.size.width >= Self.twoColumnWidth {
                        HStack(alignment: .top, spacing: DS.Space.content) {
                            rules
                            VStack(spacing: DS.Space.content) {
                                timings
                                actions
                            }
                            .frame(width: 300)
                        }
                    } else {
                        rules
                        HStack(alignment: .top, spacing: DS.Space.content) {
                            timings
                            actions.frame(height: 180)
                        }
                    }
                }
                .padding(DS.Space.module)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// The limits of the enabled rules over each meter.
    private func marks(_ bar: VitalsBar) -> [MeterMark] {
        state.config.healer.rules.enumerated().compactMap { i, rule in
            guard rule.enabled, rule.resource == bar else { return nil }
            return MeterMark(id: rule.id, fraction: rule.below / 100, help: "Regra \(i + 1) · \(Int(rule.below))%")
        }
    }

    @ViewBuilder
    private var notice: some View {
        if state.healerOn {
            switch state.healerStatus.state {
            case .barsNotFound:
                InlineNotice(tone: .failure, symbol: "exclamationmark.circle.fill", title: "Barras não encontradas.",
                             message: "O Healer não lê HP e Mana, então não aperta nada. Confira as barras na Calibração.") {
                    Button("Abrir Calibração") { state.module = .calibration }
                }
            case .outOfFocus:
                InlineNotice(tone: .attention, symbol: "pause.circle.fill", title: "Tibia fora de foco.",
                             message: "As teclas iriam para outro app, então o Healer espera. Clique na janela do Tibia para continuar.")
            case .watching, .off:
                EmptyView()
            }
        }
    }

    // MARK: - Regras de cura

    private var rules: some View {
        RulesCard(title: "Regras de cura",
                  subtitle: "De cima para baixo: a primeira regra que casa vence dentro do seu Canal. Arraste para mudar a prioridade.",
                  columns: CureRuleColumns.all,
                  rules: $state.config.healer.rules,
                  emptySymbol: "cross.case",
                  emptyText: "Adicione uma regra para o Healer apertar a hotkey de uma magia ou poção.",
                  add: { state.addCureRule() },
                  remove: { state.removeCureRule($0) },
                  move: { state.config.healer.moveRules(fromOffsets: $0, toOffset: $1) },
                  fired: { rule in state.healerOn && (state.ruleFiredAt[rule.id].map { Date().timeIntervalSince($0) < 1.5 } ?? false) },
                  fields: CureRuleFields.init)
    }

    // MARK: - Right column

    private var timings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tempos").font(.headline)
            NumberRow(title: "Cooldown Cura", unit: "s", value: $state.config.healer.spellCooldown, range: 0...10, step: 0.1,
                      help: "Tempo mínimo entre duas magias de cura")
            NumberRow(title: "Cooldown Poção", unit: "s", value: $state.config.healer.potionCooldown, range: 0...10, step: 0.1,
                      help: "Tempo mínimo entre duas poções")
            NumberRow(title: "Intervalo de leitura", unit: "s", value: $state.config.healer.interval, range: 0.05...1, step: 0.05,
                      help: "De quanto em quanto tempo o Healer lê HP e Mana (mínimo 0,05 s)")
            Text("Cada Canal tem seu cooldown: uma cura e uma poção podem disparar juntas.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var actions: some View {
        RecentActionsCard(items: state.healerActions, emptyText: "Nenhuma ação disparada ainda") { action in
            RecentActionRow(date: action.date, title: "Regra \(action.ruleNumber)", key: action.hotkey, detail: action.channel.label)
        }
    }
}

/// Columns of the Regras de cura, after "Prior." and "Ativa".
private enum CureRuleColumns {
    static let resource: CGFloat = 92
    static let below: CGFloat = 92
    static let minMana: CGFloat = 108
    static let hotkey: CGFloat = 132
    static let channel: CGFloat = 104

    static let all = [
        RuleColumn(title: "Recurso", width: resource),
        RuleColumn(title: "Abaixo de", width: below),
        RuleColumn(title: "Mana mínima", width: minMana),
        RuleColumn(title: "Hotkey", width: hotkey),
        RuleColumn(title: "Canal", width: channel),
    ]
}

/// The fields of a Regra de cura: "HP abaixo de 60% (com Mana ≥ 10%), aperta 2 — Cura".
private struct CureRuleFields: View {
    @Binding var rule: CureRule

    private typealias C = CureRuleColumns

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(rule.resource.color).frame(width: 7, height: 7)
            Picker("Recurso", selection: $rule.resource) {
                ForEach(VitalsBar.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden()
        }
        .frame(width: C.resource, alignment: .leading)
        PercentField("Abaixo de", value: $rule.below)
            .frame(width: C.below, alignment: .leading)
        PercentField("Mana mínima", value: $rule.minMana)
            .frame(width: C.minMana, alignment: .leading)
        HotkeyField(hotkey: $rule.hotkey)
            .frame(width: C.hotkey)
        Picker("Canal", selection: $rule.channel) {
            ForEach(HealChannel.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden()
        .frame(width: C.channel, alignment: .leading)
    }
}
