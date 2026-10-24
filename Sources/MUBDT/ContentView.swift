import SwiftUI
import MUBDTCore

/// The window: modules in the sidebar, the selected screen in the detail. The Cavebot and Healer
/// controls (toolbar) and their state (sidebar panel) are visible on every screen.
struct ContentView: View {
    @ObservedObject var state: AppState
    @State private var columns = NavigationSplitViewVisibility.all
    /// The sidebar was hidden because the window got narrow, not by the player.
    @State private var sidebarAutoHidden = false
    @SceneStorage("cavebotInspector") private var showInspector = true

    /// Below this width the sidebar hides and its state moves to the toolbar.
    private static let compactWidth: CGFloat = 1100

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            AppSidebar(state: state)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            VStack(spacing: 0) {
                if !state.hasAllPermissions {
                    PermissionsNotice(state: state)
                        .padding(.horizontal, DS.Space.content)
                        .padding(.vertical, 10)
                    Divider()
                }
                screen
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(state.module.title)
            .navigationSubtitle(state.subtitle(of: state.module))
            .toolbar { toolbar }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if width < Self.compactWidth, columns != .detailOnly {
                columns = .detailOnly
                sidebarAutoHidden = true
            } else if width >= Self.compactWidth, sidebarAutoHidden {
                columns = .all
                sidebarAutoHidden = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshPermissions()
        }
    }

    @ViewBuilder
    private var screen: some View {
        switch state.module {
        case .cavebot: CavebotView(state: state, showInspector: $showInspector)
        case .healer: HealerView(state: state)
        case .calibration: CalibrationView(state: state)
        case .log: LogView(state: state)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if columns == .detailOnly {
            ToolbarItem(placement: .navigation) {
                CompactStatus(state: state)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            CavebotControls(state: state)
            HealerToolbarToggle(state: state)
            TargetingToolbarToggle(state: state)
            if state.module == .cavebot {
                Button { showInspector.toggle() } label: { Label("Inspetor", systemImage: "sidebar.right") }
                    .help(showInspector ? "Ocultar inspetor" : "Mostrar inspetor")
            }
        }
    }
}

/// Iniciar cavebot · Só rastrear · Parar. While running, the start button shows what the bot is
/// doing instead.
struct CavebotControls: View {
    @ObservedObject var state: AppState

    var body: some View {
        let blocked = !state.hasAllPermissions
        HStack(spacing: 6) {
            start
            track
            Button(role: .destructive) { state.stop() } label: { Label("Parar", systemImage: "stop.fill") }
                .buttonStyle(.bordered)
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!state.isRunning)
                .help("Parar o Cavebot (⌘. ou ⌃⌥P)")
        }
        .labelStyle(.titleAndIcon)
        .disabled(blocked && !state.isRunning)
    }

    private var start: some View {
        Group {
            if state.status.mode == .walk {
                Button {} label: { Label("Andando", systemImage: "play.fill") }
                    .buttonStyle(.bordered)
                    .tint(.accentColor)
                    .allowsHitTesting(false)
            } else if state.isRunning {
                Button { state.startWalking() } label: { Label("Iniciar cavebot", systemImage: "play.fill") }
                    .buttonStyle(.bordered)
                    .disabled(true)
            } else {
                Button { state.startWalking() } label: { Label("Iniciar cavebot", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.script.waypoints.isEmpty)
            }
        }
        .help("Iniciar cavebot (⌃⌥P)")
    }

    @ViewBuilder
    private var track: some View {
        if state.status.mode == .track {
            Button {} label: { Label("Rastreando", systemImage: "scope") }
                .buttonStyle(.bordered)
                .tint(.accentColor)
                .allowsHitTesting(false)
        } else {
            Button { state.startTracking() } label: { Label("Só rastrear", systemImage: "scope") }
                .buttonStyle(.bordered)
                .disabled(state.isRunning)
                .help("Só rastrear: lê o minimapa e mostra a posição no mapa, sem clicar")
        }
    }
}

struct HealerToolbarToggle: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: Module.healer.symbol)
                .foregroundStyle(state.healerOn ? Color.green : .secondary)
            Text("Healer")
            Toggle("Healer", isOn: state.healerBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 6)
        .help("Liga e desliga o Healer (⌃⌥H)")
    }
}

/// Minimal on/off of the Targeting until its tab exists (ticket 09).
struct TargetingToolbarToggle: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "target")
                .foregroundStyle(state.targetingOn ? Color.green : .secondary)
            Text("Targeting")
            Toggle("Targeting", isOn: state.targetingBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 6)
        .help(state.targetingOn ? "Targeting: \(state.targetingStatus.message) (⌃⌥T)" : "Liga e desliga o Targeting (⌃⌥T)")
    }
}

/// The sidebar's status panel squeezed into the toolbar when the sidebar is hidden.
struct CompactStatus: View {
    @ObservedObject var state: AppState

    var body: some View {
        let vitals = state.vitalsDisplay(at: Date())
        HStack(spacing: 10) {
            StatusDot(tone: state.cavebotStatus.tone)
                .help("Cavebot: \(state.cavebotStatus.text)")
            ForEach(VitalsBar.allCases, id: \.self) { bar in
                HStack(spacing: DS.Space.tight) {
                    Text(bar.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    let value = bar == .hp ? vitals.hp : vitals.mana
                    Capsule().fill(DS.Palette.meterTrack)
                        .frame(width: 40, height: 5)
                        .overlay(alignment: .leading) {
                            Capsule().fill(vitals.stale ? DS.Palette.tertiary : bar.meterColor(value ?? 0))
                                .frame(width: 40 * min(max(value ?? 0, 0), 1))
                        }
                    Text(Format.percent(value)).font(.caption.monospaced()).monospacedDigit()
                }
            }
        }
        .padding(.horizontal, 6)
        .help("Healer: \(state.healerModuleStatus.text)")
    }
}

/// Full-width notice under the toolbar while a permission is missing.
struct PermissionsNotice: View {
    @ObservedObject var state: AppState

    var body: some View {
        let missing = [state.hasScreenPermission, state.hasAccessibilityPermission].filter { !$0 }.count
        InlineNotice(
            tone: .notice,
            symbol: "exclamationmark.triangle.fill",
            title: missing == 2 ? "O MUBDT precisa de 2 permissões do macOS" : "O MUBDT precisa de uma permissão do macOS",
            message: message
        ) {
            if !state.hasScreenPermission {
                Button {
                    TibiaCapturer.requestScreenRecordingPermission()
                    state.refreshPermissions()
                } label: { Label("Conceder Gravação de Tela", systemImage: "rectangle.dashed.badge.record") }
            }
            if !state.hasAccessibilityPermission {
                Button {
                    Input.requestAccessibilityPermission()
                    state.refreshPermissions()
                } label: { Label("Conceder Acessibilidade", systemImage: "accessibility") }
            }
        }
    }

    private var message: String {
        var parts: [String] = []
        if !state.hasScreenPermission { parts.append("sem Gravação de Tela ele não enxerga o Tibia") }
        if !state.hasAccessibilityPermission { parts.append("sem Acessibilidade ele não clica nem aperta teclas") }
        let text = parts.joined(separator: "; ")
        return text.prefix(1).uppercased() + text.dropFirst() + "."
    }
}

extension AppState {
    /// On/off of the Healer for toggles: turning it on asks for the permissions it needs.
    var healerBinding: Binding<Bool> {
        Binding(get: { self.healerOn }, set: { $0 ? self.startHealer() : self.stopHealer() })
    }

    /// On/off of the Targeting for toggles: turning it on asks for the permissions it needs and
    /// stays off without the Área do jogo.
    var targetingBinding: Binding<Bool> {
        Binding(get: { self.targetingOn }, set: { $0 ? self.startTargeting() : self.stopTargeting() })
    }
}
