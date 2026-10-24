import SwiftUI
import MUBDTCore

/// The Cavebot: script and waypoints, the map, and the selected waypoint in the inspector, so the
/// list is always next to the map.
struct CavebotView: View {
    @ObservedObject var state: AppState
    @Binding var showInspector: Bool

    var body: some View {
        HSplitView {
            WaypointColumn(state: state)
                .frame(minWidth: 240, idealWidth: 300, maxWidth: 380)
            MapPanel(state: state, map: state.map)
                .frame(minWidth: 360)
                .layoutPriority(1)
        }
        .inspector(isPresented: $showInspector) {
            WaypointInspector(state: state)
                .inspectorColumnWidth(min: 240, ideal: 280, max: 340)
        }
    }
}

/// Script header, waypoint list and the add/remove bar.
struct WaypointColumn: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            scriptHeader
                .padding(DS.Space.card)
            Divider()
            HStack {
                Text("Waypoints").groupLabelStyle()
                Spacer()
                Text("\(state.script.waypoints.count)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, DS.Space.card)
            .padding(.vertical, 6)
            if state.script.waypoints.isEmpty {
                ContentUnavailableView(
                    "Nenhum waypoint",
                    systemImage: "mappin.and.ellipse",
                    description: Text("Clique no mapa para adicionar o primeiro. O tipo segue “Clique no mapa adiciona”.")
                )
                .frame(maxHeight: .infinity)
            } else {
                WaypointList(state: state)
            }
            Divider()
            bottomBar
        }
        .background(DS.Palette.content)
    }

    private var scriptHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: DS.Space.control) {
                Image(systemName: "doc")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    TextField("Nome do script", text: $state.script.name)
                        .textFieldStyle(.plain)
                        .font(.headline)
                    Text(state.scriptFileStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Menu("Script") {
                    Button("Novo") { state.newScript() }
                    Button("Abrir…") { state.openScript() }
                    Divider()
                    Button("Salvar") { state.saveScript() }
                    Button("Salvar como…") { state.saveScript(as: true) }
                }
                .fixedSize()
                .help("Novo ⌘N · Abrir… ⌘O · Salvar ⌘S · Salvar como… ⇧⌘S")
            }
            LabeledContent("Loop") {
                Toggle("Loop", isOn: $state.script.loop)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            VStack(alignment: .leading, spacing: DS.Space.tight) {
                Text("Clique no mapa adiciona")
                Picker("Clique no mapa adiciona", selection: $state.newWaypointKind) {
                    ForEach(WaypointKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 2) {
            Button {
                if let p = state.status.position { state.addWaypoint(at: p) }
            } label: { Image(systemName: "plus").frame(width: 22, height: 18) }
                .disabled(state.status.position == nil)
                .help("Adicionar waypoint na posição do personagem")
                .accessibilityLabel("Adicionar waypoint")
            Button {
                if let id = state.selection { state.deleteWaypoint(id) }
            } label: { Image(systemName: "minus").frame(width: 22, height: 18) }
                .disabled(state.selection == nil)
                .help("Remover o waypoint selecionado")
                .accessibilityLabel("Remover waypoint")
            Spacer()
            Text("Arraste para reordenar")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, DS.Space.control)
        .padding(.vertical, 5)
    }
}

struct WaypointList: View {
    @ObservedObject var state: AppState

    var body: some View {
        List(selection: Binding(get: { state.selection }, set: { state.select($0) })) {
            ForEach(Array(state.script.waypoints.enumerated()), id: \.element.id) { i, wp in
                WaypointRow(number: i + 1, waypoint: wp, isCurrent: state.currentWaypointIndex == i)
                    .tag(wp.id)
                    .contextMenu {
                        Menu("Mudar tipo") {
                            ForEach(WaypointKind.allCases, id: \.self) { kind in
                                Button(kind.label) { state.setKind(kind, for: wp.id) }
                            }
                        }
                        Button("Abrir no tibiamaps") { NSWorkspace.shared.open(wp.position.tibiaMapsURL) }
                        Divider()
                        Button("Remover", role: .destructive) { state.deleteWaypoint(wp.id) }
                    }
            }
            .onMove { from, to in state.script.waypoints.move(fromOffsets: from, toOffset: to) }
            .onDelete { offsets in state.script.waypoints.remove(atOffsets: offsets) }
        }
        .onDeleteCommand {
            if let id = state.selection { state.deleteWaypoint(id) }
        }
    }
}

/// "2 ● Saída do templo / 32569, 32473, 7  ⌖ ATUAL"
struct WaypointRow: View {
    let number: Int
    let waypoint: Waypoint
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: DS.Space.control) {
            Text("\(number)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 22, alignment: .trailing)
            Circle()
                .fill(waypoint.kind.color)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(waypoint.label?.isEmpty == false ? waypoint.label! : waypoint.kind.label)
                    .lineLimit(1)
                Text(verbatim: waypoint.position.description)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: DS.Space.tight)
            if isCurrent { CurrentCapsule() }
        }
        .padding(.vertical, 2)
    }
}

/// The selected waypoint's fields.
struct WaypointInspector: View {
    @ObservedObject var state: AppState

    var body: some View {
        if let id = state.selection, let index = state.script.waypoints.firstIndex(where: { $0.id == id }) {
            editor(index)
        } else {
            ContentUnavailableView("Nenhum waypoint selecionado", systemImage: "mappin.and.ellipse",
                                   description: Text("Selecione um waypoint na lista ou no mapa."))
        }
    }

    private func editor(_ index: Int) -> some View {
        let wp = $state.script.waypoints[index]
        return Form {
            Section {
                Picker("Tipo", selection: wp.kind) {
                    ForEach(WaypointKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                TextField("Rótulo", text: Binding(get: { wp.wrappedValue.label ?? "" }, set: { wp.wrappedValue.label = $0.isEmpty ? nil : $0 }),
                          prompt: Text("Opcional"))
                LabeledContent("Posição") {
                    HStack(spacing: DS.Space.tight) {
                        TextField("x", value: wp.position.x, format: .number.grouping(.never))
                        TextField("y", value: wp.position.y, format: .number.grouping(.never))
                        TextField("z", value: wp.position.z, format: .number)
                            .frame(width: 32)
                    }
                    .labelsHidden()
                    .font(.callout.monospaced())
                }
                if wp.wrappedValue.kind == .walk {
                    LabeledContent("Raio de chegada") {
                        HStack(spacing: DS.Space.tight) {
                            Text("\(wp.wrappedValue.range)").monospacedDigit()
                            Stepper("Raio de chegada", value: wp.range, in: 0...10)
                                .labelsHidden()
                            Text("sqm · 0–10").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if wp.wrappedValue.kind == .useWith {
                    LabeledContent("Hotkey") {
                        HotkeyField(hotkey: Binding(get: { wp.wrappedValue.hotkey ?? "" }, set: { wp.wrappedValue.hotkey = $0 }),
                                    prompt: "ex.: F5, ctrl+r")
                            .frame(maxWidth: 130)
                    }
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Waypoint \(index + 1)").font(.headline).foregroundStyle(.primary)
                    Text("de \(state.script.waypoints.count)").foregroundStyle(.secondary)
                }
            } footer: {
                Text(help(for: wp.wrappedValue.kind))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Button { NSWorkspace.shared.open(wp.wrappedValue.position.tibiaMapsURL) } label: {
                        Label("Abrir no tibiamaps", systemImage: "arrow.up.right.square")
                    }
                    Spacer()
                    Button("Remover", role: .destructive) { state.deleteWaypoint(wp.wrappedValue.id) }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func help(for kind: WaypointKind) -> String {
        switch kind {
        case .walk: "Andar: clica no minimapa até o personagem ficar a até N sqm do ponto."
        case .stand: "Parar no tile: anda até o sqm exato."
        case .floorChange: "Escada / buraco: coloque em cima da escada, rampa ou buraco. Conta como alcançado quando o andar muda."
        case .use: "Usar (ladder): coloque na ladder ou bueiro. O bot chega ao lado e usa o sqm na tela do jogo (requer calibrar a área do jogo)."
        case .useWith: "Hotkey + clique: coloque no sqm alvo (buraco de corda, pedra da pá). O bot aperta a hotkey e clica no sqm."
        }
    }
}
