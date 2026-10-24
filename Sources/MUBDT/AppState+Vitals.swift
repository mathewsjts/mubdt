import CoreGraphics
import Foundation
import MUBDTCore

extension AppState {
    /// Reads HP and Mana from the calibration frame off the main thread, using the bars selected
    /// by hand when there are any. With "Ao vivo" on, a newer frame may arrive first; only the
    /// reading of the current frame and areas is kept, and the bars found in the previous frame
    /// are tried first, as the Healer does.
    func readCalibrationVitals() {
        guard let frame = calibrationFrame else {
            calibrationVitals = nil
            return
        }
        let image = frame.image
        let manual = config.vitalsAreas
        let previous = liveCalibration ? calibrationVitals?.areas : nil
        Task {
            let reading = await Task.detached(priority: .userInitiated) { () -> VitalsReading? in
                if let manual { return VitalsReader.read(image: image, areas: manual) }
                if let previous, let reading = VitalsReader.read(image: image, areas: previous) { return reading }
                return VitalsReader.read(image: image)
            }.value
            guard calibrationFrame?.image === image, config.vitalsAreas == manual else { return }
            calibrationVitals = reading
        }
    }

    /// Sets one bar from a selection dragged over the calibration frame (window points). The other
    /// bar comes from the areas in use (manual or detected); when there are none, the selection
    /// waits in `pending` for the other bar.
    func setBarSelection(_ bar: VitalsBar, _ rough: CGRect, pending: inout ManualBarsSelection) {
        guard let frame = calibrationFrame else { return }
        let pixels = frame.pixelRect(forPoints: rough).integral
        guard let areas = pending.select(bar, pixels, current: config.vitalsAreas ?? calibrationVitals?.areas) else {
            log("Barra de \(bar.label) selecionada; arraste agora sobre a barra de \(bar.other.label)")
            return
        }
        config.vitalsAreas = areas
        log("Barra de \(bar.label) selecionada à mão; a detecção automática das barras fica desligada")
    }

    /// The HP and Mana part of "Salvar diagnóstico": the reading, the areas used and a crop of the
    /// strip with both bars.
    func diagnoseVitals(_ frame: CapturedFrame, in dir: URL) async -> [String] {
        let image = frame.image
        let manual = config.vitalsAreas
        let reading = await Task.detached(priority: .userInitiated) { VitalsReader.read(image: image, areas: manual) }.value
        if let areas = reading?.areas ?? manual,
           let crop = image.cropping(to: areas.hp.union(areas.mana).insetBy(dx: -20, dy: -20).integral) {
            try? writePNG(crop, to: dir.appendingPathComponent("barras-com-margem-20px.png"))
        }
        return VitalsDiagnostics.lines(reading: reading, manualAreas: manual)
    }

    /// Forgets the bars selected by hand and goes back to the automatic detection.
    func clearManualBars() {
        guard config.vitalsAreas != nil else { return }
        config.vitalsAreas = nil
        log("Barras de HP e Mana: voltando à detecção automática")
    }
}

extension VitalsReading {
    /// "HP 95.7% · Mana 100.0%"
    var summary: String {
        "HP \(Percent.text(hp)) · Mana \(Percent.text(mana))"
    }
}
