import Foundation

public enum WaypointKind: String, Codable, CaseIterable, Sendable {
    /// Walk until within `range` tiles.
    case walk
    /// Walk to the exact tile.
    case stand
    /// Walk onto a tile that changes floor by itself (stairs, ramp, hole).
    case floorChange
    /// Use the tile from an adjacent tile (ladder, sewer grate).
    case use
    /// Press a hotkey and click the tile (rope, shovel).
    case useWith

    public var label: String {
        switch self {
        case .walk: "Andar"
        case .stand: "Parar no tile"
        case .floorChange: "Escada / buraco"
        case .use: "Usar (ladder)"
        case .useWith: "Hotkey + clique (corda/pá)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .walk: "W"
        case .stand: "S"
        case .floorChange: "↕"
        case .use: "U"
        case .useWith: "H"
        }
    }
}

public struct Waypoint: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var position: Position
    public var kind: WaypointKind
    /// Acceptance radius for `.walk`.
    public var range: Int
    /// Hotkey for `.useWith`, e.g. "F5" or "ctrl+r".
    public var hotkey: String?
    public var label: String?

    public init(id: UUID = UUID(), position: Position, kind: WaypointKind = .walk, range: Int = 1, hotkey: String? = nil, label: String? = nil) {
        self.id = id
        self.position = position
        self.kind = kind
        self.range = range
        self.hotkey = hotkey
        self.label = label
    }
}

public struct Script: Codable, Sendable, Equatable {
    public var name: String
    public var waypoints: [Waypoint]
    public var loop: Bool

    public init(name: String = "Novo script", waypoints: [Waypoint] = [], loop: Bool = true) {
        self.name = name
        self.waypoints = waypoints
        self.loop = loop
    }
}
