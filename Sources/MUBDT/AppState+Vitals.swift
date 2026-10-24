import CoreGraphics
import MUBDTCore

extension AppState {
    /// Reads HP and Mana from the calibration frame off the main thread. With "Ao vivo" on, a
    /// newer frame may arrive first; only the reading of the current frame is kept.
    func readCalibrationVitals() {
        guard let frame = calibrationFrame else {
            calibrationVitals = nil
            return
        }
        let image = frame.image
        Task {
            let reading = await Task.detached(priority: .userInitiated) { VitalsReader.read(image: image) }.value
            guard calibrationFrame?.image === image else { return }
            calibrationVitals = reading
        }
    }
}

extension VitalsReading {
    /// "HP 95.7% · Mana 100.0%"
    var summary: String {
        "HP \(String(format: "%.1f", hp * 100))% · Mana \(String(format: "%.1f", mana * 100))%"
    }
}
