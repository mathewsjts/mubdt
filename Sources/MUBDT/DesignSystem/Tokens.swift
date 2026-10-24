import AppKit
import SwiftUI
import MUBDTCore

/// The MUBDT design system. System colors and text styles come first; the few colors of our own
/// have a light and a dark value. Every screen takes its spacing, radii and colors from here.
enum DS {
    enum Space {
        /// Icon ↔ text, inside capsules.
        static let tight: CGFloat = 4
        /// Between the controls of one row.
        static let control: CGFloat = 8
        /// Card padding, between Form rows.
        static let card: CGFloat = 12
        /// Content and inspector padding.
        static let content: CGFloat = 16
        /// Margin of the module screens (Healer and the modules that come after it).
        static let module: CGFloat = 24
    }

    enum Radius {
        /// Buttons, fields, list rows.
        static let control: CGFloat = 6
        /// Cards, menus, notices.
        static let card: CGFloat = 8
        /// Floating panels over the map, the module icon.
        static let panel: CGFloat = 10
    }

    /// Colors with no system equivalent. Text tints are darker than the system color in light
    /// mode so they stay readable on a tinted background.
    enum Palette {
        static let okText = Color(light: 0x1A7A2A, dark: 0x5BD46E)
        static let warnText = Color(light: 0xA85600, dark: 0xFFB340)
        static let failText = Color(light: 0xC4281F, dark: 0xFF6961)
        static let accentText = Color(light: 0x0062CC, dark: 0x4DA3FF)
        static let noticeIcon = Color(light: 0xE6B800, dark: 0xFFD60A)
        /// Neutral chips and capsules, the module icon when off.
        static let fill = Color.primary.opacity(0.08)
        /// Track of the HP and Mana meters.
        static let meterTrack = Color.primary.opacity(0.09)
        /// Cards, lists and the inspector (white in light mode).
        static let content = Color(nsColor: .controlBackgroundColor)
        static let tertiary = Color(nsColor: .tertiaryLabelColor)
        /// The full dots of the Harmonia, orange as in the client; also its area in the Calibração.
        static let harmony = Color.orange
        /// The dotted ring the client draws on a Corpo com loot, over the capture in the Calibração
        /// (the same in both themes: it's drawn over the game).
        static let corpseRing = Color(red: 0.75, green: 0.9, blue: 1)
    }
}

/// The tone of a status or notice: what the bot is doing, at a glance.
enum Tone {
    /// Stopped, off, nothing to report.
    case neutral
    /// Walking, healing.
    case active
    /// Paused, Tibia out of focus.
    case attention
    /// The bot can't act: bars not found, invalid hotkey.
    case failure
    /// Something the player has to do (permissions, Chat Off).
    case notice

    /// Dots and icons.
    var color: Color {
        switch self {
        case .neutral: DS.Palette.tertiary
        case .active: .green
        case .attention: .orange
        case .failure: .red
        case .notice: DS.Palette.noticeIcon
        }
    }

    /// Text over `background`.
    var text: Color {
        switch self {
        case .neutral: .secondary
        case .active: DS.Palette.okText
        case .attention: DS.Palette.warnText
        case .failure: DS.Palette.failText
        case .notice: .primary
        }
    }

    var background: Color {
        switch self {
        case .neutral: DS.Palette.fill
        case .active: .green.opacity(0.12)
        case .attention: .orange.opacity(0.14)
        case .failure: .red.opacity(0.10)
        case .notice: .yellow.opacity(0.14)
        }
    }
}

/// A module's state in the sidebar dot, the status panel and its header.
struct ModuleStatus: Equatable {
    var text: String
    var tone: Tone
}

/// Colors of the things the player marks or reads (waypoints, calibration areas, HP and Mana).
extension WaypointKind {
    var nsColor: NSColor {
        switch self {
        case .walk: .systemBlue
        case .stand: .systemPurple
        case .floorChange: .systemYellow
        case .use: .systemOrange
        case .useWith: .systemPink
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    /// The number drawn on the waypoint: dark on the light colors (yellow, orange, pink).
    var numberNSColor: NSColor {
        switch self {
        case .walk, .stand: .white
        case .floorChange, .use, .useWith: NSColor(white: 0.11, alpha: 1)
        }
    }
}

extension VitalsBar {
    var color: Color { self == .hp ? .red : .purple }

    /// Meter fill: HP goes green → yellow → red as it drops; Mana is always purple.
    func meterColor(_ fraction: Double) -> Color {
        guard self == .hp else { return .purple }
        if fraction >= 0.6 { return .green }
        return fraction >= 0.3 ? .yellow : .red
    }
}

/// How numbers are written in the interface.
enum Format {
    private static let ptBR = Locale(identifier: "pt_BR")

    /// "78%" from 0.78, "—" without a reading.
    static func percent(_ fraction: Double?) -> String {
        guard let fraction else { return "—" }
        return "\(Int((fraction * 100).rounded()))%"
    }

    /// "1,0 s"
    static func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(ptBR)) + " s"
    }

    /// "200 ms"
    static func milliseconds(_ seconds: Double) -> String {
        "\(Int((seconds * 1000).rounded())) ms"
    }

    /// Typed seconds with a decimal comma ("1,0").
    static let secondsField = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1...2)).locale(ptBR)

    /// "00:42:18"
    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// "1 regra", "5 regras"
    static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n) \(n == 1 ? singular : plural)"
    }
}

extension Color {
    /// A color of our own with a light and a dark value (sRGB hex).
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
