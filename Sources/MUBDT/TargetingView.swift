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
            HStack(spacing: 10) {
                Text("Harmonia")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 76, alignment: .leading)
                HarmonyDots(value: state.liveHarmony, size: .large)
                Spacer(minLength: 0)
            }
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
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Regras de ataque",
                          subtitle: "De cima para baixo: a primeira regra que casa vence, se o Canal ataque estiver livre. Arraste para mudar a prioridade.") {
                Button { state.addAttackRule() } label: { Label("Adicionar regra", systemImage: "plus") }
            }
            VStack(spacing: 0) {
                AttackRuleColumns.header
                Divider()
                if state.config.targeting.rules.isEmpty {
                    ContentUnavailableView("Nenhuma regra", systemImage: "target",
                                           description: Text("Sem regras o Targeting só ataca. Adicione uma regra para ele lançar uma magia de ataque."))
                        .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(Array(state.config.targeting.rules.enumerated()), id: \.element.id) { i, rule in
                            let fired = state.targetingOn && (state.targetingActivity.firedAt[rule.id].map { Date().timeIntervalSince($0) < 1.5 } ?? false)
                            AttackRuleRow(number: i + 1, rule: binding(for: rule.id), fired: fired) { state.removeAttackRule(rule.id) }
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .listRowBackground(fired ? Color.green.opacity(0.08) : Color.clear)
                        }
                        .onMove { state.config.targeting.moveRules(fromOffsets: $0, toOffset: $1) }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(minHeight: 160, maxHeight: .infinity)
            .card(padded: false)
            InlineNotice(tone: .notice, symbol: "exclamationmark.triangle.fill",
                         title: "Hotkeys numéricas só funcionam com o Chat Off.",
                         message: "Com o chat ligado, “1” vira texto no chat. " + HotkeyField.validKeysHelp)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Looks the rule up by id, so a row being removed never reads a stale index.
    private func binding(for id: UUID) -> Binding<AttackRule> {
        Binding(
            get: { state.config.targeting.rules.first { $0.id == id } ?? AttackRule() },
            set: { new in
                guard let i = state.config.targeting.rules.firstIndex(where: { $0.id == id }) else { return }
                state.config.targeting.rules[i] = new
            }
        )
    }

    // MARK: - Right column

    private var timings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tempos").font(.headline)
            NumberRow(title: "Cooldown Ataque", unit: "s", value: $state.config.targeting.attackCooldown, range: 0...10, step: 0.1,
                      help: "Tempo mínimo entre duas magias de ataque (Canal ataque)")
            NumberRow(title: "Ignorar sem dano após", unit: "s", value: $state.config.targeting.noDamageTimeout, range: 1...120, step: 1,
                      help: "O Alvo que não perde HP por esse tempo vira Criatura ignorada (porta fechada, outro andar)")
            NumberRow(title: "Ignorada por", unit: "s", value: $state.config.targeting.ignoredDuration, range: 5...600, step: 5,
                      help: "Quanto tempo uma Criatura ignorada continua ignorada, mesmo saindo e voltando para a Battle List")
            NumberRow(title: "Intervalo de leitura", unit: "s", value: $state.config.targeting.interval, range: 0.05...1, step: 0.05,
                      help: "De quanto em quanto tempo o Targeting lê a tela (mínimo 0,05 s)")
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
                      help: "Depois da luta, vai até os Corpos com loot a até essa distância")
            NumberRow(title: "Tentativas por corpo", unit: "", value: intBinding(\.corpseAttempts), range: 1...10, step: 1,
                      help: "Desiste de um corpo depois de tantas tentativas sem o anel sumir")
            Text("Aperta Quick Loot quando o Alvo morre e, depois da luta, anda até os corpos que ainda têm loot.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func intBinding(_ keyPath: WritableKeyPath<TargetingConfig, Int>) -> Binding<Double> {
        Binding(get: { Double(state.config.targeting[keyPath: keyPath]) },
                set: { state.config.targeting[keyPath: keyPath] = Int($0.rounded()) })
    }

    private var lootAndKeys: some View {
        HStack(alignment: .top, spacing: DS.Space.content) {
            loot
            keys
        }
        .fixedSize(horizontal: false, vertical: true)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
        VStack(alignment: .leading, spacing: 6) {
            Text("Últimas ações").font(.headline)
            if state.targetingActivity.recent.isEmpty {
                Text("Nenhuma ação ainda")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(state.targetingActivity.recent) { record in
                            let line = ActionLine(record, config: state.config.targeting)
                            HStack(spacing: DS.Space.control) {
                                Text(Format.time.string(from: record.date))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                Text(line.title)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 0)
                                if let key = line.key { CodeChip(text: key) }
                            }
                            .font(.callout)
                            .frame(height: 26)
                            .overlay(alignment: .bottom) { Divider() }
                            .help(record.action.summary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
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

/// "Cooldown Ataque   [2,0] s ⇅": a number typed or stepped, clamped to its range.
private struct NumberRow: View {
    let title: String
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let help: String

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
            Text(unit).foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
            Stepper(title, value: clamped, in: range, step: step)
                .labelsHidden()
        }
        .help(help)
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

/// Column widths shared by the rules' header and rows.
private enum AttackRuleColumns {
    static let handle: CGFloat = 20
    static let priority: CGFloat = 34
    static let enabled: CGFloat = 36
    static let area: CGFloat = 112
    static let minCreatures: CGFloat = 64
    static let minMana: CGFloat = 76
    static let minHarmony: CGFloat = 70
    static let cooldown: CGFloat = 70
    static let hotkey: CGFloat = 112
    static let remove: CGFloat = 24
    static let spacing: CGFloat = 8

    static var header: some View {
        HStack(spacing: spacing) {
            Color.clear.frame(width: handle)
            Text("Prior.").frame(width: priority, alignment: .leading)
            Text("Ativa").frame(width: enabled, alignment: .leading)
            Text("Área").frame(width: area, alignment: .leading)
            Text("Criaturas").frame(width: minCreatures, alignment: .leading)
                .help("Mínimo de Criaturas na área")
            Text("Mana mín.").frame(width: minMana, alignment: .leading)
            Text("Harmonia").frame(width: minHarmony, alignment: .leading)
                .help("Harmonia mínima (Monk)")
            Text("Cooldown").frame(width: cooldown, alignment: .leading)
            Text("Hotkey").frame(width: hotkey, alignment: .leading)
            Spacer(minLength: 0)
            Color.clear.frame(width: remove)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 28)
    }
}

/// One Regra de ataque: "with at least 3 Criaturas around (and Mana at least 20%), press 4".
struct AttackRuleRow: View {
    let number: Int
    @Binding var rule: AttackRule
    var fired = false
    let remove: () -> Void

    private typealias C = AttackRuleColumns

    var body: some View {
        HStack(spacing: C.spacing) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(DS.Palette.tertiary)
                .frame(width: C.handle)
                .help("Arraste para mudar a prioridade")
            Text("\(number)")
                .font(.caption.monospaced().bold())
                .frame(width: 22, height: 22)
                .background(DS.Palette.fill, in: Circle())
                .frame(width: C.priority, alignment: .leading)
                .opacity(fieldOpacity)
            Toggle("Ativa", isOn: $rule.enabled)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .frame(width: C.enabled, alignment: .leading)
            Group {
                Picker("Área", selection: $rule.area) {
                    ForEach(AttackArea.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .frame(width: C.area, alignment: .leading)
                .help(areaHelp)
                minCreaturesField
                    .frame(width: C.minCreatures, alignment: .leading)
                minManaField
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
            .opacity(fieldOpacity)
            ruleState
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: remove) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .frame(width: C.remove)
                .help("Remover regra")
                .accessibilityLabel("Remover regra")
        }
        .frame(minHeight: 32)
    }

    private var fieldOpacity: Double { rule.enabled ? 1 : 0.45 }

    private var areaHelp: String {
        switch rule.area {
        case .alvo: "Magia de alvo único: casa quando há Alvo"
        case .aoRedor: "Magia em volta do personagem: conta as Criaturas nos 8 sqm vizinhos"
        case .direcional: "Onda ou raio à frente: vira para o lado com mais Criaturas (até 3 sqm) e conta as do cone"
        }
    }

    @ViewBuilder
    private var ruleState: some View {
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

    /// Empty field: no minimum.
    private var minManaField: some View {
        HStack(spacing: DS.Space.tight) {
            TextField("Mana mínima", value: $rule.minMana, format: .number.precision(.fractionLength(0...1)), prompt: Text("—"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 52)
            Text("%").foregroundStyle(.secondary)
        }
        .help("Opcional: a regra só dispara com pelo menos essa Mana. Vazio = sem mínimo.")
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
