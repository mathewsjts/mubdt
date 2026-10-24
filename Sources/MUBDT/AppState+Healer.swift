import Foundation
import MUBDTCore

extension AppState {
    func setUpHealer() {
        healer.update(config: config)
        healer.onStatus = { [weak self] status in self?.healerStatus = status }
        healer.onLog = { [weak self] text in self?.log(text) }
        healer.onFrame = { [weak self] frame in self?.receiveHealerFrame(frame) }
    }

    /// With "Ao vivo" on and the Cavebot stopped, the Healer's frames keep the Calibração
    /// readout live (the Cavebot's frames, which also bring the minimap, take precedence).
    private func receiveHealerFrame(_ frame: CapturedFrame) {
        guard liveCalibration, calibrationFrame != nil, !bot.isRunning,
              Date().timeIntervalSince(lastHealerCalibrationFrame) >= 0.2
        else { return }
        lastHealerCalibrationFrame = Date()
        calibrationFrame = frame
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
