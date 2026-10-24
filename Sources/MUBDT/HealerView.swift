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
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Regras de cura",
                          subtitle: "De cima para baixo: a primeira regra que casa vence dentro do seu Canal. Arraste para mudar a prioridade.") {
                Button { state.addCureRule() } label: { Label("Adicionar regra", systemImage: "plus") }
            }
            VStack(spacing: 0) {
                CureRuleColumns.header
                Divider()
                if state.config.healer.rules.isEmpty {
                    ContentUnavailableView("Nenhuma regra", systemImage: "cross.case",
                                           description: Text("Adicione uma regra para o Healer apertar a hotkey de uma magia ou poção."))
                        .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(Array(state.config.healer.rules.enumerated()), id: \.element.id) { i, rule in
                            let fired = state.healerOn && (state.ruleFiredAt[rule.id].map { Date().timeIntervalSince($0) < 1.5 } ?? false)
                            CureRuleRow(number: i + 1, rule: binding(for: rule.id), fired: fired) { state.removeCureRule(rule.id) }
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .listRowBackground(fired ? Color.green.opacity(0.08) : Color.clear)
                        }
                        .onMove { state.config.healer.moveRules(fromOffsets: $0, toOffset: $1) }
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
    private func binding(for id: UUID) -> Binding<CureRule> {
        Binding(
            get: { state.config.healer.rules.first { $0.id == id } ?? CureRule() },
            set: { new in
                guard let i = state.config.healer.rules.firstIndex(where: { $0.id == id }) else { return }
                state.config.healer.rules[i] = new
            }
        )
    }

    // MARK: - Right column

    private var timings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tempos").font(.headline)
            secondsRow("Cooldown Cura", value: $state.config.healer.spellCooldown, range: 0...10, step: 0.1,
                       help: "Tempo mínimo entre duas magias de cura")
            secondsRow("Cooldown Poção", value: $state.config.healer.potionCooldown, range: 0...10, step: 0.1,
                       help: "Tempo mínimo entre duas poções")
            secondsRow("Intervalo de leitura", value: $state.config.healer.interval, range: 0.05...1, step: 0.05,
                       help: "De quanto em quanto tempo o Healer lê HP e Mana (mínimo 0,05 s)")
            Text("Cada Canal tem seu cooldown: uma cura e uma poção podem disparar juntas.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func secondsRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, help: String) -> some View {
        let clamped = Binding(get: { value.wrappedValue }, set: { value.wrappedValue = min(max($0, range.lowerBound), range.upperBound) })
        return HStack(spacing: DS.Space.control) {
            Text(title)
            Spacer(minLength: DS.Space.control)
            TextField(title, value: clamped, format: Format.secondsField)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .font(.callout.monospaced())
                .frame(width: 52)
            Text("s").foregroundStyle(.secondary)
            Stepper(title, value: clamped, in: range, step: step)
                .labelsHidden()
        }
        .help(help)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Últimas ações").font(.headline)
            if state.healerActions.isEmpty {
                Text("Nenhuma ação disparada ainda")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(state.healerActions) { action in
                            HStack(spacing: DS.Space.control) {
                                Text(Format.time.string(from: action.date))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                Text("Regra \(action.ruleNumber)")
                                Spacer(minLength: 0)
                                CodeChip(text: action.hotkey)
                                Text(action.channel.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 40, alignment: .trailing)
                            }
                            .font(.callout)
                            .frame(height: 26)
                            .overlay(alignment: .bottom) { Divider() }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

/// Column widths shared by the rules' header and rows.
private enum CureRuleColumns {
    static let handle: CGFloat = 20
    static let priority: CGFloat = 34
    static let enabled: CGFloat = 36
    static let resource: CGFloat = 92
    static let below: CGFloat = 92
    static let minMana: CGFloat = 108
    static let hotkey: CGFloat = 132
    static let channel: CGFloat = 104
    static let remove: CGFloat = 24
    static let spacing: CGFloat = 8

    static var header: some View {
        HStack(spacing: spacing) {
            Color.clear.frame(width: handle)
            Text("Prior.").frame(width: priority, alignment: .leading)
            Text("Ativa").frame(width: enabled, alignment: .leading)
            Text("Recurso").frame(width: resource, alignment: .leading)
            Text("Abaixo de").frame(width: below, alignment: .leading)
            Text("Mana mínima").frame(width: minMana, alignment: .leading)
            Text("Hotkey").frame(width: hotkey, alignment: .leading)
            Text("Canal").frame(width: channel, alignment: .leading)
            Spacer(minLength: 0)
            Color.clear.frame(width: remove)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 28)
    }
}

/// One Regra de cura: "if HP below 60% (and Mana at least 10%), press 2 — Cura".
struct CureRuleRow: View {
    let number: Int
    @Binding var rule: CureRule
    var fired = false
    let remove: () -> Void

    private typealias C = CureRuleColumns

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
                HStack(spacing: 6) {
                    Circle().fill(rule.resource.color).frame(width: 7, height: 7)
                    Picker("Recurso", selection: $rule.resource) {
                        ForEach(VitalsBar.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                }
                .frame(width: C.resource, alignment: .leading)
                percentField("Abaixo de", value: $rule.below)
                    .frame(width: C.below, alignment: .leading)
                percentField("Mana mínima", value: $rule.minMana)
                    .frame(width: C.minMana, alignment: .leading)
                HotkeyField(hotkey: $rule.hotkey)
                    .frame(width: C.hotkey)
                Picker("Canal", selection: $rule.channel) {
                    ForEach(HealChannel.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .frame(width: C.channel, alignment: .leading)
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

    private func percentField(_ title: String, value: Binding<Double>) -> some View {
        HStack(spacing: DS.Space.tight) {
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 52)
            Text("%").foregroundStyle(.secondary)
        }
    }

    /// Empty field: no minimum.
    private func percentField(_ title: String, value: Binding<Double?>) -> some View {
        HStack(spacing: DS.Space.tight) {
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)), prompt: Text("—"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 52)
            Text("%").foregroundStyle(.secondary)
        }
        .help("Opcional: a regra só dispara com pelo menos essa Mana. Vazio = sem mínimo.")
    }
}
