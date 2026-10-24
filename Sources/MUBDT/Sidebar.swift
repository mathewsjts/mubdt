import SwiftUI
import MUBDTCore

/// Modules and tools, with the live state of the Cavebot, the Healer and the Targeting at the bottom.
struct AppSidebar: View {
    @ObservedObject var state: AppState

    var body: some View {
        List(selection: Binding(get: { state.module }, set: { if let m = $0 { state.module = m } })) {
            Section("Módulos") {
                ForEach(Module.cases(in: .modules)) { row($0) }
            }
            Section("Ferramentas") {
                ForEach(Module.cases(in: .tools)) { row($0) }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            LiveStatusPanel(state: state)
                .padding(10)
        }
    }

    private func row(_ module: Module) -> some View {
        HStack {
            Label(module.title, systemImage: module.symbol)
            Spacer()
            if let status = state.status(of: module) {
                StatusDot(tone: status.tone)
                    .help(status.text)
            }
        }
        .tag(module)
    }
}

/// Cavebot (state, message, position), Healer (state, HP, Mana) and Targeting (state, Alvo,
/// Harmonia), always in sight.
struct LiveStatusPanel: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.control) {
            header("Cavebot", state.cavebotStatus)
            Text(state.cavebotMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            HStack(spacing: 6) {
                Image(systemName: "location.fill").foregroundStyle(.secondary)
                Text(verbatim: state.status.position?.description ?? "—")
                Spacer(minLength: 0)
                if state.status.position != nil {
                    Text("\(Int(state.status.score * 100))%")
                        .foregroundStyle(.secondary)
                        .help("Confiança da localização")
                }
            }
            .font(.caption.monospaced())
            .monospacedDigit()
            Divider()
            header("Healer", state.healerModuleStatus)
            // Ticks so "Última leitura há N s" keeps counting with the Healer off.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VitalsMeters(vitals: state.vitalsDisplay(at: context.date))
            }
            Divider()
            header("Targeting", state.targetingModuleStatus)
            LiveMeter(label: "Alvo", value: state.alvoHp, color: VitalsBar.hp.meterColor)
            if let harmony = state.liveHarmony {
                HStack(spacing: 8) {
                    Text("Harmonia")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    HarmonyDots(value: harmony)
                }
            }
        }
        .padding(.top, 10)
        .padding([.horizontal, .bottom], DS.Space.card)
        .background(DS.Palette.content, in: RoundedRectangle(cornerRadius: DS.Radius.panel))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.panel).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
    }

    /// The module and its status on one line; the status goes under the title when it doesn't fit
    /// ("Todas as Criaturas ignoradas", a narrow sidebar) instead of being cut.
    private func header(_ title: String, _ status: ModuleStatus) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(title).font(.callout.weight(.semibold))
                Spacer(minLength: 0)
                StatusCapsule(status: status).fixedSize()
            }
            VStack(alignment: .leading, spacing: DS.Space.tight) {
                Text(title).font(.callout.weight(.semibold))
                StatusCapsule(status: status)
            }
        }
    }
}

/// HP and Mana meters with the note of an old or missing reading.
struct VitalsMeters: View {
    let vitals: VitalsDisplay
    var size = LiveMeter.Size.compact
    var marks: (VitalsBar) -> [MeterMark] = { _ in [] }

    var body: some View {
        VStack(alignment: .leading, spacing: size == .large ? 10 : 6) {
            LiveMeter(bar: .hp, value: vitals.hp, stale: vitals.stale, marks: marks(.hp), size: size)
            LiveMeter(bar: .mana, value: vitals.mana, stale: vitals.stale, marks: marks(.mana), size: size)
            if let note = vitals.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, size == .large ? 50 : 42)
            }
        }
    }
}
