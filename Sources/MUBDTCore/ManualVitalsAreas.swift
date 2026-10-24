import CoreGraphics
import Foundation

/// Builds the HP and Mana areas selected by hand, one dragged bar at a time. A bar dragged
/// before the other is known (neither selected nor detected) waits here for its pair.
public struct ManualBarsSelection: Equatable, Sendable {
    private var dragged: [VitalsBar: CGRect] = [:]

    public init() {}

    /// The bar dragged so far that is still waiting for the other one.
    public func pending(_ bar: VitalsBar) -> CGRect? {
        dragged[bar]
    }

    /// Records the area dragged over `bar`.
    /// - Parameter current: the areas in use now (manual or detected), which supply the other bar.
    /// - Returns: the complete areas to save, or nil while the other bar is still unknown.
    public mutating func select(_ bar: VitalsBar, _ rect: CGRect, current: VitalsAreas?) -> VitalsAreas? {
        dragged[bar] = rect
        guard let hp = dragged[.hp] ?? current?.hp, let mana = dragged[.mana] ?? current?.mana else { return nil }
        self = ManualBarsSelection()
        return VitalsAreas(hp: hp, mana: mana)
    }
}

/// The HP and Mana part of "Salvar diagnóstico", to investigate wrong readings.
public enum VitalsDiagnostics {
    public static func lines(reading: VitalsReading?, manualAreas: VitalsAreas?) -> [String] {
        let source = manualAreas == nil ? "auto" : "manual"
        let values = reading.map { "hp=\(percent($0.hp)) mana=\(percent($0.mana))" } ?? "nil (barras não encontradas)"
        let areas = reading?.areas ?? manualAreas
        return [
            "vitals: \(values) source=\(source)",
            "vitalsAreas(px): \(areas.map(describe) ?? "nil")",
        ]
    }

    private static func percent(_ fraction: Double) -> String {
        String(format: "%.1f%%", fraction * 100)
    }

    private static func describe(_ areas: VitalsAreas) -> String {
        "hp=\(describe(areas.hp)) mana=\(describe(areas.mana))"
    }

    private static func describe(_ r: CGRect) -> String {
        "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))"
    }
}
