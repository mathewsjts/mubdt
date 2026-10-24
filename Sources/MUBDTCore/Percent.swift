import Foundation

/// How percentages are written everywhere (UI, Log, diagnóstico, CLI).
public enum Percent {
    /// "95.7%" from 0.957.
    /// - Parameter dropsZeroDecimal: writes a whole percentage without decimals ("60%" instead of
    ///   "60.0%"), for thresholds typed by the user.
    public static func text(_ fraction: Double, dropsZeroDecimal: Bool = false) -> String {
        let value = fraction * 100
        // Rounded to the decimal shown first: 0.6 * 100 is 60.00000000000001.
        let shown = (value * 10).rounded() / 10
        if dropsZeroDecimal && shown == shown.rounded() { return "\(Int(shown))%" }
        return String(format: "%.1f%%", value)
    }
}
