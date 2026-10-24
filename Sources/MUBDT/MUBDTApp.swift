import AppKit
import SwiftUI
import MUBDTCore

@main
struct MUBDTApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("MUBDT") {
            ContentView(state: state)
                .frame(minWidth: 1100, minHeight: 680)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Novo script") { state.newScript() }.keyboardShortcut("n")
                Button("Abrir script…") { state.openScript() }.keyboardShortcut("o")
                Button("Salvar script") { state.saveScript() }.keyboardShortcut("s")
                Button("Salvar script como…") { state.saveScript(as: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (swift run) instead of the .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct ContentView: View {
    @ObservedObject var state: AppState
    @State private var tab = Tab.map

    enum Tab { case map, calibration, healer, log }

    var body: some View {
        NavigationSplitView {
            Sidebar(state: state)
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 460)
        } detail: {
            switch tab {
            case .map: MapPanel(state: state, map: state.map)
            case .calibration: CalibrationView(state: state)
            case .healer: HealerView(state: state)
            case .log: LogView(state: state)
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $tab) {
                    Text("Mapa").tag(Tab.map)
                    Text("Calibração").tag(Tab.calibration)
                    Text("Healer").tag(Tab.healer)
                    Text("Log").tag(Tab.log)
                }
                .pickerStyle(.segmented)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshPermissions()
        }
    }
}

struct LogView: View {
    @ObservedObject var state: AppState

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Spacer()
                Button("Limpar") { state.logs.removeAll() }
            }
            ScrollViewReader { proxy in
                List(state.logs) { line in
                    Text("\(Self.time.string(from: line.date))  \(line.text)")
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .id(line.id)
                }
                .onChange(of: state.logs.count) {
                    if let last = state.logs.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .padding(12)
    }
}
