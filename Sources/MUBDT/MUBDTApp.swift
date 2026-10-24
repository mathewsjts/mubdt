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
                .frame(minWidth: 860, minHeight: 680)
        }
        .defaultSize(width: 1440, height: 900)
        .windowToolbarStyle(.unified)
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
