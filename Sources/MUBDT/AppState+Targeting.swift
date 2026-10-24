import Foundation
import MUBDTCore

extension AppState {
    func setUpTargeting() {
        targeting.update(config: config)
        targeting.onStatus = { [weak self] status in self?.targetingStatus = status }
        targeting.onLog = { [weak self] text in self?.log(text, module: .targeting) }
    }

    /// Doesn't start without the Área do jogo: says why in the Log instead.
    func startTargeting() {
        refreshPermissions()
        guard hasAccessibilityPermission else {
            Input.requestAccessibilityPermission()
            log("Conceda a permissão de Acessibilidade para o Targeting atacar", module: .targeting, isError: true)
            return
        }
        if !hasScreenPermission { TibiaCapturer.requestScreenRecordingPermission() }
        do {
            try targeting.start()
            targetingOn = true
        } catch {
            log(error.localizedDescription, module: .targeting, isError: true)
        }
    }

    func stopTargeting() {
        targeting.stop()
        targetingOn = false
    }

    func toggleTargeting() {
        if targetingOn { stopTargeting() } else { startTargeting() }
    }
}
