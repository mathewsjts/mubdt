import CoreGraphics
import Foundation

/// Where a Regra de ataque counts Criaturas.
public enum AttackArea: String, Codable, CaseIterable, Sendable {
    /// Single-target spell: counts 1 when there is an Alvo.
    case alvo
    /// Area spell around the character: Criaturas on the 8 neighbouring sqm.
    case aoRedor
    /// Wave or beam in front of the character: Criaturas in the cone of the side it will face.
    case direcional

    public var label: String {
        switch self {
        case .alvo: "Alvo"
        case .aoRedor: "Ao redor"
        case .direcional: "Direcional"
        }
    }
}

/// "With at least 3 Criaturas around and Mana ≥ 20%, press 4": one entry of the Targeting's
/// ordered list.
public struct AttackRule: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var enabled = true
    /// A key configured in Tibia's action bar, in the format `Input.parseHotkey` accepts.
    public var hotkey = "1"
    public var area: AttackArea = .alvo
    /// Criaturas the area needs to hold.
    public var minCreatures = 1
    /// Percent (0–100) of Mana the rule needs, if any.
    public var minMana: Double?
    /// Harmonia (0…5) the rule needs, if any: a Monk's Spender asks for 5.
    public var minHarmony: Int?
    /// Seconds the spell itself takes to be cast again, on top of the Canal ataque's cooldown.
    public var cooldown = 2.0

    public init(enabled: Bool = true, hotkey: String = "1", area: AttackArea = .alvo, minCreatures: Int = 1, minMana: Double? = nil, minHarmony: Int? = nil, cooldown: Double = 2) {
        self.enabled = enabled
        self.hotkey = hotkey
        self.area = area
        self.minCreatures = minCreatures
        self.minMana = minMana
        self.minHarmony = minHarmony
        self.cooldown = cooldown
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AttackRule()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        hotkey = try c.decodeIfPresent(String.self, forKey: .hotkey) ?? d.hotkey
        area = try c.decodeIfPresent(AttackArea.self, forKey: .area) ?? d.area
        minCreatures = try c.decodeIfPresent(Int.self, forKey: .minCreatures) ?? d.minCreatures
        minMana = try c.decodeIfPresent(Double.self, forKey: .minMana)
        minHarmony = try c.decodeIfPresent(Int.self, forKey: .minHarmony)
        cooldown = try c.decodeIfPresent(Double.self, forKey: .cooldown) ?? d.cooldown
    }

    /// "Ao redor ≥ 3 com Mana ≥ 20% e Harmonia ≥ 5", for the Log.
    public var summary: String {
        var text = area == .alvo ? "Alvo" : "\(area.label) ≥ \(minCreatures)"
        var extra: [String] = []
        if let minMana { extra.append("Mana ≥ \(Percent.text(minMana / 100, dropsZeroDecimal: true))") }
        if let minHarmony { extra.append("Harmonia ≥ \(minHarmony)") }
        if !extra.isEmpty { text += " com " + extra.joined(separator: " e ") }
        return text
    }

    /// A rule whose hotkey can't be pressed never fires; the UI flags it.
    public var hasValidHotkey: Bool { Input.parseHotkey(hotkey) != nil }

    /// Whether the rule fires (cooldowns aside), with an Alvo marked.
    /// - Parameters:
    ///   - creatures: Criaturas in the rule's area.
    ///   - mana: Mana from 0 to 1; nil when it wasn't read, and then a rule that needs it doesn't fire.
    ///   - harmony: Harmonia 0…5; nil when it wasn't read, likewise.
    public func matches(creatures: Int, mana: Double?, harmony: Int?) -> Bool {
        guard enabled, hasValidHotkey, creatures >= minCreatures else { return false }
        if let minMana, (mana ?? -1) * 100 < minMana { return false }
        if let minHarmony, (harmony ?? -1) < minHarmony { return false }
        return true
    }
}

/// The four sides the character can face.
public enum TurnDirection: String, Codable, CaseIterable, Sendable {
    case north, east, south, west

    public var label: String {
        switch self {
        case .north: "norte"
        case .east: "leste"
        case .south: "sul"
        case .west: "oeste"
        }
    }
}

/// The keys that turn the character in Tibia without walking (Shift+WASD by default).
public struct TurnKeys: Codable, Equatable, Sendable {
    public var north = "shift+w"
    public var east = "shift+d"
    public var south = "shift+s"
    public var west = "shift+a"

    public init(north: String = "shift+w", east: String = "shift+d", south: String = "shift+s", west: String = "shift+a") {
        self.north = north
        self.east = east
        self.south = south
        self.west = west
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TurnKeys()
        north = try c.decodeIfPresent(String.self, forKey: .north) ?? d.north
        east = try c.decodeIfPresent(String.self, forKey: .east) ?? d.east
        south = try c.decodeIfPresent(String.self, forKey: .south) ?? d.south
        west = try c.decodeIfPresent(String.self, forKey: .west) ?? d.west
    }

    public subscript(direction: TurnDirection) -> String {
        switch direction {
        case .north: north
        case .east: east
        case .south: south
        case .west: west
        }
    }
}

/// Regras de ataque, timings and keys of the Targeting. Whether it is on is not saved.
public struct TargetingConfig: Codable, Equatable, Sendable {
    /// In priority order: the first matching rule wins.
    public var rules: [AttackRule] = []
    /// Seconds between two uses of the Canal ataque.
    public var attackCooldown = 2.0
    /// Seconds an Alvo may go without losing HP before it becomes a Criatura ignorada.
    public var noDamageTimeout = 10.0
    /// Seconds a Criatura ignorada stays ignored.
    public var ignoredDuration = 60.0
    /// Tibia's Quick Loot hotkey.
    public var quickLootHotkey = "r"
    /// Stops attacking (Tibia's default is Esc) when the Alvo is ignored and no other Criatura is left.
    public var stopAttackHotkey = "esc"
    public var turnKeys = TurnKeys()
    /// Sqm around the character searched for Corpos com loot after a fight.
    public var corpseRadius = 4
    /// Quick Loot tries on a Corpo com loot before giving up on it.
    public var corpseAttempts = 3
    /// Seconds between two readings.
    public var interval = 0.2
    /// Battle List and Harmonia selected by hand, in captured window pixels; used instead of the
    /// automatic detection when set.
    public var battleListArea: CGRect?
    public var harmonyArea: CGRect?

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TargetingConfig()
        rules = try c.decodeIfPresent([AttackRule].self, forKey: .rules) ?? d.rules
        attackCooldown = try c.decodeIfPresent(Double.self, forKey: .attackCooldown) ?? d.attackCooldown
        noDamageTimeout = try c.decodeIfPresent(Double.self, forKey: .noDamageTimeout) ?? d.noDamageTimeout
        ignoredDuration = try c.decodeIfPresent(Double.self, forKey: .ignoredDuration) ?? d.ignoredDuration
        quickLootHotkey = try c.decodeIfPresent(String.self, forKey: .quickLootHotkey) ?? d.quickLootHotkey
        stopAttackHotkey = try c.decodeIfPresent(String.self, forKey: .stopAttackHotkey) ?? d.stopAttackHotkey
        turnKeys = try c.decodeIfPresent(TurnKeys.self, forKey: .turnKeys) ?? d.turnKeys
        corpseRadius = try c.decodeIfPresent(Int.self, forKey: .corpseRadius) ?? d.corpseRadius
        corpseAttempts = try c.decodeIfPresent(Int.self, forKey: .corpseAttempts) ?? d.corpseAttempts
        interval = try c.decodeIfPresent(Double.self, forKey: .interval) ?? d.interval
        battleListArea = try c.decodeIfPresent(CGRect.self, forKey: .battleListArea)
        harmonyArea = try c.decodeIfPresent(CGRect.self, forKey: .harmonyArea)
    }

    /// Moves rules as a drag in the list does (SwiftUI's `onMove` offsets). The new position is
    /// the new priority.
    public mutating func moveRules(fromOffsets source: IndexSet, toOffset destination: Int) {
        rules.moveElements(fromOffsets: source, toOffset: destination)
    }
}
