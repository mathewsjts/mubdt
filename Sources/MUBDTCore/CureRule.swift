import Foundation

/// The kind of action of a Regra de cura. Each Canal has its own cooldown in Tibia, so a healing
/// spell and a potion can be used at the same time, but not two of the same Canal. Shown as "Cura"
/// (not "Magia", which the Targeting's Canal ataque would make ambiguous); the saved value stays
/// `spell` so older configs keep opening.
public enum HealChannel: String, Codable, CaseIterable, Sendable {
    case spell, potion

    public var label: String { self == .spell ? "Cura" : "Poção" }
}

/// "If HP is below 60% and Mana at least 10%, press 2": one entry of the Healer's ordered list.
public struct CureRule: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var enabled = true
    public var resource: VitalsBar = .hp
    /// Percent (0–100): the rule matches while the resource is strictly below it.
    public var below = 50.0
    /// Percent (0–100) of Mana the rule needs, if any.
    public var minMana: Double?
    /// A key configured in Tibia's action bar, in the format `Input.parseHotkey` accepts.
    public var hotkey = "1"
    public var channel: HealChannel = .spell

    public init(enabled: Bool = true, resource: VitalsBar = .hp, below: Double = 50, minMana: Double? = nil, hotkey: String = "1", channel: HealChannel = .spell) {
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
        resource = try c.decodeIfPresent(VitalsBar.self, forKey: .resource) ?? d.resource
        below = try c.decodeIfPresent(Double.self, forKey: .below) ?? d.below
        minMana = try c.decodeIfPresent(Double.self, forKey: .minMana)
        hotkey = try c.decodeIfPresent(String.self, forKey: .hotkey) ?? d.hotkey
        channel = try c.decodeIfPresent(HealChannel.self, forKey: .channel) ?? d.channel
    }

    /// "HP abaixo de 60% com Mana ≥ 10% (Cura)", for the Log.
    public var summary: String {
        var text = "\(resource.label) abaixo de \(Percent.text(below / 100, dropsZeroDecimal: true))"
        if let minMana { text += " com Mana ≥ \(Percent.text(minMana / 100, dropsZeroDecimal: true))" }
        return text + " (\(channel.label))"
    }

    /// A rule whose hotkey can't be pressed never fires; the UI flags it.
    public var hasValidHotkey: Bool { Input.parseHotkey(hotkey) != nil }

    /// Whether the rule fires for this reading (cooldowns aside).
    public func matches(_ reading: VitalsReading) -> Bool {
        let value = reading[resource] * 100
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
