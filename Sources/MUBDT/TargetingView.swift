import SwiftUI
import MUBDTCore

/// The Targeting: header with on/off, the Alvo and the Harmonia, the Regras de ataque on the left,
/// timings, loot, keys and the last actions on the right.
struct TargetingView: View {
    @ObservedObject var state: AppState

    /// Below this content width the right column drops under the rules.
    private static let twoColumnWidth: CGFloat = 1100

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(module: .targeting, status: state.targetingModuleStatus, isOn: state.targetingBinding,
                         caption: "⌃⌥T · abre desligado") {
                live
            }
            GeometryReader { geo in
                if geo.size.width >= Self.twoColumnWidth {
                    VStack(alignment: .leading, spacing: DS.Space.content) {
                        notice
                        HStack(alignment: .top, spacing: DS.Space.content) {
                            VStack(spacing: DS.Space.content) {
                                rules
                                lootAndKeys
                            }
                            VStack(spacing: DS.Space.content) {
                                timings
                                actions
                            }
                            .frame(width: 300)
                        }
                    }
                    .padding(DS.Space.module)
                } else {
                    // Too narrow for both columns and too much to fit under the rules: scrolls.
                    ScrollView {
                        VStack(alignment: .leading, spacing: DS.Space.content) {
                            notice
                            rules.frame(height: 340)
                            lootAndKeys
                            HStack(alignment: .top, spacing: DS.Space.content) {
                                timings
                                actions.frame(height: 200)
                            }
                        }
                        .padding(DS.Space.module)
                    }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header

    /// The Alvo's HP and the Harmonia, live.
    private var live: some View {
        VStack(alignment: .leading, spacing: 10) {
            LiveMeter(label: "Alvo", value: state.alvoHp, color: VitalsBar.hp.meterColor, size: .large, labelWidth: 76)
            HarmonyRow(value: state.liveHarmony, size: .large, labelWidth: 76)
            Text(alvoNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 86)
        }
    }

    /// "Alvo no sqm (1, 0)", "Sem Alvo", "Sem leitura com o Targeting desligado"
    private var alvoNote: String {
        guard state.targetingOn else { return "Sem leitura com o Targeting desligado" }
        let status = state.targetingStatus
        guard status.alvo != nil else { return "Sem Alvo" }
        return status.alvoSqm.map { "Alvo no sqm \($0)" } ?? "Alvo fora da Área do jogo"
    }

    @ViewBuilder
    private var notice: some View {
        if state.config.gameRect == nil {
            InlineNotice(tone: .failure, symbol: "exclamationmark.circle.fill", title: "Área do jogo não calibrada.",
                         message: "O Targeting lê as Criaturas, o Alvo e os corpos nela, então não liga sem ela. Selecione os 15×11 sqm na Calibração.") {
                Button("Abrir Calibração") { state.module = .calibration }
            }
        } else if state.targetingOn {
            switch state.targetingStatus.state {
            case .battleListNotFound:
                InlineNotice(tone: .failure, symbol: "exclamationmark.circle.fill", title: "Battle List não encontrada.",
                             message: "O Targeting não sabe quem atacar, então não clica em nada e o Cavebot anda. Abra a Battle List no Tibia ou selecione-a na Calibração.") {
                    Button("Abrir Calibração") { state.module = .calibration }
                }
            case .outOfFocus:
                InlineNotice(tone: .attention, symbol: "pause.circle.fill", title: "Tibia fora de foco.",
                             message: "Os cliques e as teclas iriam para outro app, então o Targeting espera. Clique na janela do Tibia para continuar.")
            case .attacking, .choosing, .noCreatures, .allIgnored, .looting, .off:
                EmptyView()
            }
        }
    }

    // MARK: - Regras de ataque

    private var rules: some View {
        RulesCard(title: "Regras de ataque",
                  subtitle: "De cima para baixo: a primeira regra que casa vence, se o Canal ataque estiver livre. Arraste para mudar a prioridade.",
                  columns: AttackRuleColumns.all,
                  rules: $state.config.targeting.rules,
                  emptySymbol: "target",
                  emptyText: "Sem regras o Targeting só ataca. Adicione uma regra para ele lançar uma magia de ataque.",
                  add: { state.addAttackRule() },
                  remove: { state.removeAttackRule($0) },
                  move: { state.config.targeting.moveRules(fromOffsets: $0, toOffset: $1) },
                  fired: { rule in state.targetingOn && (state.targetingActivity.firedAt[rule.id].map { Date().timeIntervalSince($0) < 1.5 } ?? false) },
                  fields: AttackRuleFields.init)
    }

    // MARK: - Right column

    private var timings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tempos").font(.headline)
            NumberRow(title: "Cooldown Ataque", unit: "s", value: $state.config.targeting.attackCooldown, range: 0...10, step: 0.1,
                      help: "Tempo mínimo entre duas magias de ataque (Canal ataque)", unitWidth: 26)
            NumberRow(title: "Ignorar sem dano após", unit: "s", value: $state.config.targeting.noDamageTimeout, range: 1...120, step: 1,
                      help: "O Alvo que não perde HP por esse tempo vira Criatura ignorada (porta fechada, outro andar)", unitWidth: 26)
            NumberRow(title: "Ignorada por", unit: "s", value: $state.config.targeting.ignoredDuration, range: 5...600, step: 5,
                      help: "Quanto tempo uma Criatura ignorada continua ignorada, mesmo saindo e voltando para a Battle List", unitWidth: 26)
            NumberRow(title: "Intervalo de leitura", unit: "s", value: $state.config.targeting.interval, range: 0.05...1, step: 0.05,
                      help: "De quanto em quanto tempo o Targeting lê a tela (mínimo 0,05 s)", unitWidth: 26)
            Text("O Canal ataque é separado dos Canais do Healer: uma magia de ataque e uma cura saem no mesmo turno.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var loot: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Loot").font(.headline)
            KeyRow(title: "Quick Loot", hotkey: $state.config.targeting.quickLootHotkey,
                   help: "Hotkey de Quick Loot do Tibia: saqueia todos os corpos em volta")
            NumberRow(title: "Raio dos corpos", unit: "sqm", value: intBinding(\.corpseRadius), range: 1...7, step: 1,
                      help: "Depois da luta, vai até os Corpos com loot a até essa distância", unitWidth: 26)
            NumberRow(title: "Tentativas por corpo", unit: "", value: intBinding(\.corpseAttempts), range: 1...10, step: 1,
                      help: "Desiste de um corpo depois de tantas tentativas sem o anel sumir", unitWidth: 26)
            Text("Aperta Quick Loot quando o Alvo morre e, depois da luta, anda até os corpos que ainda têm loot.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private func intBinding(_ keyPath: WritableKeyPath<TargetingConfig, Int>) -> Binding<Double> {
        Binding(get: { Double(state.config.targeting[keyPath: keyPath]) },
                set: { state.config.targeting[keyPath: keyPath] = Int($0.rounded()) })
    }

    private var lootAndKeys: some View {
        // Each card as tall as its content: a fixed size here would measure the captions at a
        // narrow width and ask for a huge height (mubdt-ui, Armadilhas).
        HStack(alignment: .top, spacing: DS.Space.content) {
            loot
            keys
        }
    }

    private var keys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Teclas").font(.headline)
            KeyRow(title: "Parar ataque", hotkey: $state.config.targeting.stopAttackHotkey,
                   help: "Para de atacar quando o Alvo é ignorado e não sobra outra Criatura (Esc no Tibia)")
            Grid(alignment: .leading, horizontalSpacing: DS.Space.control, verticalSpacing: DS.Space.control) {
                GridRow {
                    turnKeyCell(.north)
                    turnKeyCell(.south)
                }
                GridRow {
                    turnKeyCell(.west)
                    turnKeyCell(.east)
                }
            }
            Text("Teclas de virar sem andar. Antes de uma Regra direcional, vira para o lado com mais Criaturas.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    /// "Virar norte [⌨ shift+w]"
    @ViewBuilder
    private func turnKeyCell(_ direction: TurnDirection) -> some View {
        Text("Virar \(direction.label)")
            .gridColumnAlignment(.leading)
            .help("Vira o personagem para o \(direction.label) sem andar")
        HotkeyField(hotkey: turnKey(direction), prompt: "ex.: shift+w")
            .frame(width: 100)
    }

    private func turnKey(_ direction: TurnDirection) -> Binding<String> {
        Binding(
            get: { state.config.targeting.turnKeys[direction] },
            set: { new in
                switch direction {
                case .north: state.config.targeting.turnKeys.north = new
                case .east: state.config.targeting.turnKeys.east = new
                case .south: state.config.targeting.turnKeys.south = new
                case .west: state.config.targeting.turnKeys.west = new
                }
            }
        )
    }

    private var actions: some View {
        RecentActionsCard(items: state.targetingActivity.recent, emptyText: "Nenhuma ação ainda") { record in
            let line = ActionLine(record, config: state.config.targeting)
            RecentActionRow(date: record.date, title: line.title, key: line.key)
                .help(record.action.summary)
        }
    }
}

/// One row of "Últimas ações": what was done and the key pressed, if any.
private struct ActionLine {
    var title: String
    var key: String?

    init(_ record: TargetingActionRecord, config: TargetingConfig) {
        switch record.action {
        case let .attacked(row):
            title = "Atacou a entrada \(row + 1)"
        case let .ignored(sqm, reason):
            title = "Ignorou" + (sqm.map { " \($0)" } ?? "") + ": \(reason.label)"
        case .stoppedAttack:
            title = "Parou de atacar"
            key = config.stopAttackHotkey
        case let .turned(direction, creatures):
            title = "Virou para o \(direction.label) · \(creatures)"
            key = config.turnKeys[direction]
        case let .cast(rule, creatures):
            title = "Regra \(record.ruleNumber.map(String.init) ?? "?") · \(Format.count(creatures, "Criatura", "Criaturas"))"
            key = rule.hotkey
        case let .quickLoot(corpse):
            title = corpse.map { "Quick Loot no corpo \($0)" } ?? "Quick Loot: o Alvo morreu"
            key = config.quickLootHotkey
        case let .walkedToCorpse(corpse):
            title = "Andou até o corpo \(corpse)"
        case let .gaveUpCorpse(corpse):
            title = "Desistiu do corpo \(corpse)"
        }
    }
}

/// "Quick Loot   [⌨ r]"
private struct KeyRow: View {
    let title: String
    @Binding var hotkey: String
    let help: String

    var body: some View {
        HStack(spacing: DS.Space.control) {
            Text(title)
            Spacer(minLength: DS.Space.control)
            HotkeyField(hotkey: $hotkey, prompt: "ex.: r")
                .frame(width: 120)
        }
        .help(help)
    }
}

/// Columns of the Regras de ataque, after "Prior." and "Ativa".
private enum AttackRuleColumns {
    static let area: CGFloat = 112
    static let minCreatures: CGFloat = 64
    static let minMana: CGFloat = 76
    static let minHarmony: CGFloat = 70
    static let cooldown: CGFloat = 70
    static let hotkey: CGFloat = 112

    static let all = [
        RuleColumn(title: "Área", width: area),
        RuleColumn(title: "Criaturas", width: minCreatures, help: "Mínimo de Criaturas na área"),
        RuleColumn(title: "Mana mín.", width: minMana),
        RuleColumn(title: "Harmonia", width: minHarmony, help: "Harmonia mínima (Monk)"),
        RuleColumn(title: "Cooldown", width: cooldown),
        RuleColumn(title: "Hotkey", width: hotkey),
    ]
}

/// The fields of a Regra de ataque: "com pelo menos 3 Criaturas ao redor (e Mana ≥ 20%), aperta 4".
private struct AttackRuleFields: View {
    @Binding var rule: AttackRule

    private typealias C = AttackRuleColumns

    var body: some View {
        Picker("Área", selection: $rule.area) {
            ForEach(AttackArea.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden()
        .frame(width: C.area, alignment: .leading)
        .help(areaHelp)
        minCreaturesField
            .frame(width: C.minCreatures, alignment: .leading)
        PercentField("Mana mínima", value: $rule.minMana)
            .frame(width: C.minMana, alignment: .leading)
        Picker("Harmonia mínima", selection: $rule.minHarmony) {
            Text("—").tag(Int?.none)
            ForEach(1...HarmonyReader.dots, id: \.self) { Text("≥ \($0)").tag(Int?.some($0)) }
        }
        .labelsHidden()
        .frame(width: C.minHarmony, alignment: .leading)
        .help("Opcional: a regra só dispara com pelo menos essa Harmonia (Monk). Um Spender pede 5.")
        cooldownField
            .frame(width: C.cooldown, alignment: .leading)
        HotkeyField(hotkey: $rule.hotkey)
            .frame(width: C.hotkey)
    }

    private var areaHelp: String {
        switch rule.area {
        case .alvo: "Magia de alvo único: casa quando há Alvo"
        case .aoRedor: "Magia em volta do personagem: conta as Criaturas nos 8 sqm vizinhos"
        case .direcional: "Onda ou raio à frente: vira para o lado com mais Criaturas (até 3 sqm) e conta as do cone"
        }
    }

    /// The Alvo area always counts 1: no minimum to set.
    @ViewBuilder
    private var minCreaturesField: some View {
        if rule.area == .alvo {
            Text("—")
                .foregroundStyle(.secondary)
                .help("Uma magia de alvo único só precisa do Alvo")
        } else {
            HStack(spacing: DS.Space.tight) {
                TextField("Criaturas", value: Binding(get: { rule.minCreatures }, set: { rule.minCreatures = max(1, $0) }),
                          format: .number)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 36)
                Stepper("Criaturas", value: $rule.minCreatures, in: 1...20)
                    .labelsHidden()
            }
            .help("Mínimo de Criaturas na área para lançar a magia")
        }
    }

    private var cooldownField: some View {
        HStack(spacing: DS.Space.tight) {
            TextField("Cooldown", value: Binding(get: { rule.cooldown }, set: { rule.cooldown = min(max($0, 0), 600) }),
                      format: Format.secondsField)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 48)
            Text("s").foregroundStyle(.secondary)
        }
        .help("Cooldown da própria magia, além do Canal ataque")
    }
}
