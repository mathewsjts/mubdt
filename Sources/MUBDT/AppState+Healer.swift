import Foundation
import MUBDTCore

extension AppState {
    func setUpHealer() {
        healer.update(config: config)
        healer.onStatus = { [weak self] status in self?.receiveHealerStatus(status) }
        healer.onLog = { [weak self] text in self?.log(text, module: .healer) }
        healer.onFrame = { [weak self] frame in self?.receiveLiveFrame(frame) }
    }

    /// Keeps the last reading and the hotkeys pressed, for the meters and "Últimas ações".
    private func receiveHealerStatus(_ status: HealerStatus) {
        healerStatus = status
        let now = Date()
        if let hp = status.hp, let mana = status.mana {
            lastVitals = VitalsSnapshot(hp: hp, mana: mana, date: now)
        }
        guard !status.fired.isEmpty else { return }
        for rule in status.fired {
            ruleFiredAt[rule.id] = now
            let number = (config.healer.rules.firstIndex { $0.id == rule.id } ?? 0) + 1
            healerActions.insert(HealerAction(date: now, ruleNumber: number, hotkey: rule.hotkey, channel: rule.channel), at: 0)
        }
        if healerActions.count > 50 { healerActions.removeLast(healerActions.count - 50) }
    }

    /// With "Ao vivo" on and the Cavebot stopped, the Healer's and the Targeting's frames keep
    /// the Calibração readout live (the Cavebot's frames, which also bring the minimap, take
    /// precedence).
    func receiveLiveFrame(_ frame: CapturedFrame) {
        guard liveCalibration, calibrationFrame != nil, !bot.isRunning,
              Date().timeIntervalSince(lastLiveCalibrationFrame) >= 0.2
        else { return }
        lastLiveCalibrationFrame = Date()
        calibrationFrame = frame
    }

    func startHealer() {
        refreshPermissions()
        guard hasAccessibilityPermission else {
            Input.requestAccessibilityPermission()
            log("Conceda a permissão de Acessibilidade para o Healer apertar as hotkeys", module: .healer, isError: true)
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
