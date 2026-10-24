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
