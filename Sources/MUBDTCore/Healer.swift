import Foundation

/// The kind of action of a Regra de cura. Each Canal has its own cooldown in Tibia, so a spell
/// and a potion can be used at the same time, but not two of the same Canal.
public enum HealChannel: String, Codable, CaseIterable, Sendable {
    case spell, potion

    public var label: String { self == .spell ? "Magia" : "Poção" }
}

/// "If HP is below 60% and Mana at least 10%, press 2": one entry of the Healer's ordered list.
public struct CureRule: Codable, Equatable, Identifiable, Sendable {
    public enum Resource: String, Codable, CaseIterable, Sendable {
        case hp, mana

        public var label: String { self == .hp ? "HP" : "Mana" }
    }

    public var id = UUID()
    public var enabled = true
    public var resource: Resource = .hp
    /// Percent (0–100): the rule matches while the resource is strictly below it.
    public var below = 50.0
    /// Percent (0–100) of Mana the rule needs, if any.
    public var minMana: Double?
    /// A key configured in Tibia's action bar, in the format `Input.parseHotkey` accepts.
    public var hotkey = "1"
    public var channel: HealChannel = .spell

    public init(enabled: Bool = true, resource: Resource = .hp, below: Double = 50, minMana: Double? = nil, hotkey: String = "1", channel: HealChannel = .spell) {
        self.enabled = enabled
        self.resource = resource
        self.below = below
        self.minMana = minMana
        self.hotkey = hotkey
        self.channel = channel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CureRule()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        resource = try c.decodeIfPresent(Resource.self, forKey: .resource) ?? d.resource
        below = try c.decodeIfPresent(Double.self, forKey: .below) ?? d.below
        minMana = try c.decodeIfPresent(Double.self, forKey: .minMana)
        hotkey = try c.decodeIfPresent(String.self, forKey: .hotkey) ?? d.hotkey
        channel = try c.decodeIfPresent(HealChannel.self, forKey: .channel) ?? d.channel
    }

    /// "HP abaixo de 60% com Mana ≥ 10% (Magia)", for the Log.
    public var summary: String {
        var text = "\(resource.label) abaixo de \(Self.percent(below))"
        if let minMana { text += " com Mana ≥ \(Self.percent(minMana))" }
        return text + " (\(channel.label))"
    }

    private static func percent(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))%" : String(format: "%.1f%%", value)
    }

    /// A rule whose hotkey can't be pressed never fires; the UI flags it.
    public var hasValidHotkey: Bool { Input.parseHotkey(hotkey) != nil }

    /// Whether the rule fires for this reading (cooldowns aside).
    public func matches(_ reading: VitalsReading) -> Bool {
        let value = (resource == .hp ? reading.hp : reading.mana) * 100
        return enabled && hasValidHotkey && value < below && minMana.map { reading.mana * 100 >= $0 } ?? true
    }
}

public struct HealerConfig: Codable, Equatable, Sendable {
    /// In priority order: the first matching rule of each Canal wins.
    public var rules: [CureRule] = []
    /// Seconds between two uses of the same Canal.
    public var spellCooldown = 1.0
    public var potionCooldown = 1.0
    /// Seconds between two readings of the bars.
    public var interval = 0.1

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = HealerConfig()
        rules = try c.decodeIfPresent([CureRule].self, forKey: .rules) ?? d.rules
        spellCooldown = try c.decodeIfPresent(Double.self, forKey: .spellCooldown) ?? d.spellCooldown
        potionCooldown = try c.decodeIfPresent(Double.self, forKey: .potionCooldown) ?? d.potionCooldown
        interval = try c.decodeIfPresent(Double.self, forKey: .interval) ?? d.interval
    }

    /// Moves rules as a drag in the list does (SwiftUI's `onMove` offsets: `destination` is the
    /// position before the move). The new position is the new priority.
    public mutating func moveRules(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moved = source.filter(rules.indices.contains).map { rules[$0] }
        let before = source.filter { $0 < destination }.count
        for i in source.sorted(by: >) where rules.indices.contains(i) { rules.remove(at: i) }
        rules.insert(contentsOf: moved, at: min(max(0, destination - before), rules.count))
    }

    public func cooldown(for channel: HealChannel) -> TimeInterval {
        channel == .spell ? spellCooldown : potionCooldown
    }
}

/// What one decision step saw and did, for the UI and the Log.
public struct HealerStatus: Equatable, Sendable {
    /// Fractions from 0 to 1; nil when the bars weren't read.
    public var hp: Double?
    public var mana: Double?
    public var message: String
    /// Rules whose hotkey was pressed in this step.
    public var fired: [CureRule]

    public init(hp: Double? = nil, mana: Double? = nil, message: String = "", fired: [CureRule] = []) {
        self.hp = hp
        self.mana = mana
        self.message = message
        self.fired = fired
    }
}

/// The Healer's decision, one step per reading of the bars. The keyboard and the clock are
/// injected so it can run without the game.
public struct HealerDecision {
    public static let barsNotFound = "barras não encontradas"
    public static let outOfFocus = "Tibia fora de foco"
    public static let watching = "Vigiando HP e Mana"

    private let keyboard: (String) -> Bool
    private let clock: () -> Date
    private var lastUse: [HealChannel: Date] = [:]

    /// - Parameters:
    ///   - keyboard: presses a hotkey; false when it couldn't.
    ///   - clock: the current instant.
    public init(keyboard: @escaping (String) -> Bool, clock: @escaping () -> Date) {
        self.keyboard = keyboard
        self.clock = clock
    }

    /// For each Canal whose cooldown has passed, presses the hotkey of its first matching rule.
    /// Nothing is pressed without a reading or with Tibia out of focus.
    public mutating func step(reading: VitalsReading?, tibiaFocused: Bool, config: HealerConfig) -> HealerStatus {
        guard let reading else { return HealerStatus(message: Self.barsNotFound) }
        var status = HealerStatus(hp: reading.hp, mana: reading.mana, message: Self.watching)
        // Keys only go to Tibia through the frontmost app; it's never brought to the front.
        guard tibiaFocused else {
            status.message = Self.outOfFocus
            return status
        }
        let now = clock()
        for channel in HealChannel.allCases {
            if let last = lastUse[channel], now.timeIntervalSince(last) < config.cooldown(for: channel) { continue }
            guard let rule = config.rules.first(where: { $0.channel == channel && $0.matches(reading) }) else { continue }
            if keyboard(rule.hotkey) {
                lastUse[channel] = now
                status.fired.append(rule)
            }
        }
        return status
    }
}
