import Foundation

/// A tile in Tibia world coordinates. z = 0 is the highest floor, 7 is ground level, 15 the deepest.
public struct Position: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int
    public var z: Int

    public init(x: Int, y: Int, z: Int) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var description: String { "\(x), \(y), \(z)" }

    /// Distance in steps ignoring floors (Tibia allows diagonal steps).
    public func chebyshev(to other: Position) -> Int {
        max(abs(x - other.x), abs(y - other.y))
    }

    public func offset(dx: Int, dy: Int) -> Position {
        Position(x: x + dx, y: y + dy, z: z)
    }

    public var tibiaMapsURL: URL {
        URL(string: "https://tibiamaps.io/map#\(x),\(y),\(z):2")!
    }

    /// Accepts "32416,32150,7", "32416 32150 7", "#32416,32150,7:1" or a full tibiamaps.io URL.
    /// Returns the position and the tibiamaps zoom level when present.
    public static func parse(_ text: String) -> (position: Position, zoom: Int?)? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = s.firstIndex(of: "#") {
            s = String(s[s.index(after: hash)...])
        }
        var zoom: Int?
        if let colon = s.firstIndex(of: ":") {
            zoom = Int(s[s.index(after: colon)...].trimmingCharacters(in: .whitespaces))
            s = String(s[..<colon])
        }
        let numbers = s.split(whereSeparator: { !$0.isNumber && $0 != "-" }).compactMap { Int($0) }
        guard numbers.count == 3, (0...15).contains(numbers[2]) else { return nil }
        return (Position(x: numbers[0], y: numbers[1], z: numbers[2]), zoom)
    }
}
