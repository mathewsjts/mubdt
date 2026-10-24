import CoreGraphics
import Foundation
import MUBDTCore

/// An area of the Targeting that can be selected by hand in the Calibração.
enum TargetingArea {
    case battleList, harmony

    var label: String {
        switch self {
        case .battleList: "Battle List"
        case .harmony: "Harmonia"
        }
    }
}

extension AppState {
    func setUpTargeting() {
        targeting.update(config: config)
        targeting.onStatus = { [weak self] status in self?.receiveTargetingStatus(status) }
        targeting.onLog = { [weak self] text in self?.log(text, module: .targeting) }
        targeting.onFrame = { [weak self] frame in self?.receiveLiveFrame(frame) }
    }

    /// Keeps the live state and what was done, for "Últimas ações" and the rule that blinks.
    private func receiveTargetingStatus(_ status: TargetingStatus) {
        targetingStatus = status
        guard !status.actions.isEmpty else { return }
        targetingActivity.record(status, rules: config.targeting.rules, at: Date())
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

    var targetingModuleStatus: ModuleStatus {
        guard targetingOn else { return ModuleStatus(text: "Desligado", tone: .neutral) }
        let state = targetingStatus.state
        switch state {
        case .attacking, .choosing, .looting, .noCreatures: return ModuleStatus(text: state.message, tone: .active)
        case .allIgnored, .outOfFocus: return ModuleStatus(text: state.message, tone: .attention)
        case .battleListNotFound: return ModuleStatus(text: state.message, tone: .failure)
        case .off: return ModuleStatus(text: "Ligando…", tone: .neutral)
        }
    }

    /// The Alvo's HP (0…1) while the Targeting is on and fighting.
    var alvoHp: Double? { targetingOn ? targetingStatus.alvo?.hp : nil }

    /// The Harmonia while the Targeting is on and reads it (only a Monk has it).
    var liveHarmony: Int? { targetingOn ? targetingStatus.harmony : nil }

    /// Adds a rule at the end of the list (lowest priority).
    func addAttackRule() {
        config.targeting.rules.append(AttackRule())
    }

    func removeAttackRule(_ id: UUID) {
        config.targeting.rules.removeAll { $0.id == id }
    }

    // MARK: - Calibração

    /// Reads the Battle List, the Harmonia, the Criaturas and the corpses in the calibration frame
    /// off the main thread, as the Targeting does. With "Ao vivo" on, newer frames arrive while
    /// it reads: they aren't read on top of each other, the newest is read when it's done.
    func readCalibrationTargeting() {
        guard let frame = calibrationFrame else {
            calibrationTargeting = nil
            return
        }
        guard !calibrationTargetingReading else {
            calibrationTargetingStale = true
            return
        }
        calibrationTargetingReading = true
        let image = frame.image
        let game = config.gameRect.map { frame.pixelRect(forPoints: $0) }
        let list = config.targeting.battleListArea, harmony = config.targeting.harmonyArea
        Task {
            let readout = await Task.detached(priority: .userInitiated) {
                TargetingReadout.read(image: image, gameArea: game, battleListArea: list, harmonyArea: harmony)
            }.value
            calibrationTargetingReading = false
            if calibrationFrame?.image === image, config.gameRect.map({ frame.pixelRect(forPoints: $0) }) == game,
               config.targeting.battleListArea == list, config.targeting.harmonyArea == harmony {
                calibrationTargeting = readout
            }
            if calibrationTargetingStale {
                calibrationTargetingStale = false
                readCalibrationTargeting()
            }
        }
    }

    /// The area selected by hand, in captured pixels; nil while it's detected automatically.
    func manualArea(_ area: TargetingArea) -> CGRect? {
        switch area {
        case .battleList: config.targeting.battleListArea
        case .harmony: config.targeting.harmonyArea
        }
    }

    func setManualArea(_ area: TargetingArea, _ rect: CGRect?) {
        switch area {
        case .battleList: config.targeting.battleListArea = rect
        case .harmony: config.targeting.harmonyArea = rect
        }
    }

    /// Sets the Battle List or the Harmonia from a selection dragged over the calibration frame
    /// (window points); the automatic detection stays off for it until cleared.
    func setTargetingSelection(_ area: TargetingArea, _ rough: CGRect) {
        guard let frame = calibrationFrame else { return }
        setManualArea(area, frame.pixelRect(forPoints: rough).integral)
        log("\(area.label) selecionada à mão; a detecção automática fica desligada", module: .targeting)
    }

    /// Forgets the area selected by hand and goes back to the automatic detection.
    func clearManualArea(_ area: TargetingArea) {
        guard manualArea(area) != nil else { return }
        setManualArea(area, nil)
        log("\(area.label): voltando à detecção automática", module: .targeting)
    }

    /// The Targeting part of "Salvar diagnóstico": the readings, the areas used and crops of the
    /// Battle List and of the Harmonia.
    func diagnoseTargeting(_ frame: CapturedFrame, in dir: URL) async -> [String] {
        let image = frame.image
        let game = config.gameRect.map { frame.pixelRect(forPoints: $0) }
        let list = config.targeting.battleListArea, harmony = config.targeting.harmonyArea
        let readout = await Task.detached(priority: .userInitiated) {
            TargetingReadout.read(image: image, gameArea: game, battleListArea: list, harmonyArea: harmony)
        }.value
        let crops = [
            ("battle-list-com-margem-20px.png", readout.battleList?.area ?? list),
            ("harmonia-com-margem-20px.png", readout.harmony?.area ?? harmony),
        ]
        for (name, area) in crops {
            guard let area, let crop = image.cropping(to: area.insetBy(dx: -20, dy: -20).integral) else { continue }
            try? writePNG(crop, to: dir.appendingPathComponent(name))
        }
        return TargetingDiagnostics.lines(readout, manualBattleList: list != nil, manualHarmony: harmony != nil)
    }
}
