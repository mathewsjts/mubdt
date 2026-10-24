import Foundation
import MUBDTCore

extension AppState {
    func setUpHealer() {
        healer.update(config: config)
        healer.onStatus = { [weak self] status in self?.healerStatus = status }
        healer.onLog = { [weak self] text in self?.log(text) }
    }

    func startHealer() {
        refreshPermissions()
        guard hasAccessibilityPermission else {
            Input.requestAccessibilityPermission()
            log("Conceda a permissão de Acessibilidade para o Healer apertar as hotkeys")
            return
        }
        if !hasScreenPermission { TibiaCapturer.requestScreenRecordingPermission() }
        healer.start()
        healerOn = true
    }

    func stopHealer() {
        healer.stop()
        healerOn = false
    }

    func toggleHealer() {
        if healerOn { stopHealer() } else { startHealer() }
    }

    /// Adds a rule at the end of the list (lowest priority).
    func addCureRule() {
        config.healer.rules.append(CureRule())
    }

    func removeCureRule(_ id: UUID) {
        config.healer.rules.removeAll { $0.id == id }
    }
}
