import Foundation

extension Array {
    /// Moves elements as a drag in a list does (SwiftUI's `onMove` offsets: `destination` is the
    /// position before the move). Offsets out of the array are left out.
    mutating func moveElements(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moved = source.filter(indices.contains).map { self[$0] }
        let before = source.filter { $0 < destination }.count
        for i in source.sorted(by: >) where indices.contains(i) { remove(at: i) }
        insert(contentsOf: moved, at: Swift.min(Swift.max(0, destination - before), count))
    }
}
