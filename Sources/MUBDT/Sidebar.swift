import SwiftUI
import MUBDTCore

/// Bot controls, waypoint list and the selected waypoint's editor.
struct Sidebar: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BotControls(state: state)
                .padding(12)
            Divider()
            scriptHeader
                .padding(12)
            WaypointList(state: state)
            if let id = state.selection, let index = state.script.waypoints.firstIndex(where: { $0.id == id }) {
                Divider()
                WaypointEditor(state: state, index: index)
                    .padding(12)
            }
        }
    }

    private var scriptHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Nome do script", text: $state.script.name)
                    .textFieldStyle(.roundedBorder)
                Toggle("Loop", isOn: $state.script.loop)
            }
            HStack {
                Button("Novo") { state.newScript() }
                Button("Abrir…") { state.openScript() }
                Button("Salvar") { state.saveScript() }
                Button("Salvar como…") { state.saveScript(as: true) }
            }
            .controlSize(.small)
            Picker("Clique no mapa adiciona", selection: $state.newWaypointKind) {
                ForEach(WaypointKind.allCases, id: \.self) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .controlSize(.small)
        }
    }
}

struct BotControls: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if state.isRunning {
                    Button(role: .destructive) { state.stop() } label: { Label("Parar", systemImage: "stop.fill") }
                        .keyboardShortcut(".", modifiers: .command)
                } else {
                    Button { state.startWalking() } label: { Label("Iniciar cavebot", systemImage: "play.fill") }
                        .disabled(state.script.waypoints.isEmpty)
                    Button { state.startTracking() } label: { Label("Só rastrear", systemImage: "scope") }
                        .help("Lê o minimapa e mostra a posição no mapa, sem clicar")
                }
                Spacer()
            }
            .controlSize(.large)

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                GridRow {
                    Text("Posição").foregroundStyle(.secondary)
                    Text(verbatim: state.status.position?.description ?? "—").font(.system(.body, design: .monospaced))
                }
                GridRow {
                    Text("Confiança").foregroundStyle(.secondary)
                    Text(state.status.position == nil ? "—" : "\(Int(state.status.score * 100))%")
                }
                GridRow {
                    Text("Status").foregroundStyle(.secondary)
                    Text(state.status.message.isEmpty ? "Parado" : state.status.message).lineLimit(2)
                }
            }
            .font(.callout)

            if !state.hasScreenPermission || !state.hasAccessibilityPermission {
                VStack(alignment: .leading, spacing: 4) {
                    if !state.hasScreenPermission {
                        Button("Conceder Gravação de Tela") { TibiaCapturer.requestScreenRecordingPermission(); state.refreshPermissions() }
                    }
                    if !state.hasAccessibilityPermission {
                        Button("Conceder Acessibilidade (cliques)") { Input.requestAccessibilityPermission(); state.refreshPermissions() }
                    }
                }
                .controlSize(.small)
            }
            Text("⌃⌥P inicia/para o cavebot e ⌃⌥H liga/desliga o Healer, de qualquer lugar")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct WaypointList: View {
    @ObservedObject var state: AppState

    var body: some View {
        List(selection: Binding(get: { state.selection }, set: { state.select($0) })) {
            ForEach(Array(state.script.waypoints.enumerated()), id: \.element.id) { i, wp in
                HStack(spacing: 8) {
                    Text("\(i + 1)")
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 26, alignment: .trailing)
                        .foregroundStyle(.secondary)
                    Circle()
                        .fill(Color(nsColor: MapCanvasView.color(for: wp.kind)))
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(wp.label?.isEmpty == false ? wp.label! : wp.kind.label)
                        Text(verbatim: wp.position.description)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if state.isRunning && state.status.mode == .walk && state.status.waypointIndex == i {
                        Image(systemName: "figure.walk").foregroundStyle(.green)
                    }
                }
                .tag(wp.id)
                .contextMenu {
                    Button("Remover") { state.deleteWaypoint(wp.id) }
                }
            }
            .onMove { from, to in state.script.waypoints.move(fromOffsets: from, toOffset: to) }
            .onDelete { offsets in state.script.waypoints.remove(atOffsets: offsets) }
        }
        .overlay {
            if state.script.waypoints.isEmpty {
                Text("Clique no mapa para adicionar waypoints.\nBotão direito para mais opções.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .onDeleteCommand {
            if let id = state.selection { state.deleteWaypoint(id) }
        }
    }
}

struct WaypointEditor: View {
    @ObservedObject var state: AppState
    let index: Int

    private var wp: Binding<Waypoint> { $state.script.waypoints[index] }

    var body: some View {
        Form {
            Picker("Tipo", selection: wp.kind) {
                ForEach(WaypointKind.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            TextField("Rótulo", text: Binding(get: { wp.wrappedValue.label ?? "" }, set: { wp.wrappedValue.label = $0.isEmpty ? nil : $0 }))
            HStack {
                TextField("x", value: wp.position.x, format: .number.grouping(.never))
                TextField("y", value: wp.position.y, format: .number.grouping(.never))
                TextField("z", value: wp.position.z, format: .number)
                    .frame(width: 40)
            }
            if wp.wrappedValue.kind == .walk {
                Stepper("Raio de chegada: \(wp.wrappedValue.range)", value: wp.range, in: 0...10)
            }
            if wp.wrappedValue.kind == .useWith {
                TextField("Hotkey (ex: F5, ctrl+r)", text: Binding(get: { wp.wrappedValue.hotkey ?? "" }, set: { wp.wrappedValue.hotkey = $0 }))
            }
            Text(help(for: wp.wrappedValue.kind))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Remover", role: .destructive) { state.deleteWaypoint(wp.wrappedValue.id) }
                Button("Abrir no tibiamaps") { NSWorkspace.shared.open(wp.wrappedValue.position.tibiaMapsURL) }
            }
            .controlSize(.small)
        }
        .formStyle(.columns)
    }

    private func help(for kind: WaypointKind) -> String {
        switch kind {
        case .walk: "Anda até ficar a até N sqm do ponto."
        case .stand: "Anda até o sqm exato."
        case .floorChange: "Coloque em cima da escada/rampa/buraco. Considera alcançado quando o andar muda."
        case .use: "Coloque na ladder/bueiro. O bot chega ao lado e usa o sqm na tela do jogo (requer calibrar a área do jogo)."
        case .useWith: "Coloque no sqm alvo (buraco de corda, pedra da pá). O bot aperta a hotkey e clica no sqm."
        }
    }
}
