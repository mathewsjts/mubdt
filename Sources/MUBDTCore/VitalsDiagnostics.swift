import CoreGraphics
import Foundation

/// The HP and Mana part of "Salvar diagnóstico", to investigate wrong readings.
public enum VitalsDiagnostics {
    public static func lines(reading: VitalsReading?, manualAreas: VitalsAreas?) -> [String] {
        let source = manualAreas == nil ? "auto" : "manual"
        let values = reading.map { "hp=\(Percent.text($0.hp)) mana=\(Percent.text($0.mana))" } ?? "nil (barras não encontradas)"
        let areas = reading?.areas ?? manualAreas
        return [
            "vitals: \(values) source=\(source)",
            "vitalsAreas(px): \(areas.map(describe) ?? "nil")",
        ]
    }

    private static func describe(_ areas: VitalsAreas) -> String {
        "hp=\(describe(areas.hp)) mana=\(describe(areas.mana))"
    }

    private static func describe(_ r: CGRect) -> String {
        "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))"
    }
}
