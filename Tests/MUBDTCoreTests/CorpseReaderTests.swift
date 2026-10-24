import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

@Test func findsCorpseWithLootRing() throws {
    // The Footman's corpse 2 sqm east and 1 south, with the dotted ring, before the loot.
    let name = "jogo-13.35.20"
    let corpses = try #require(CorpseReader.read(image: try fixture(name), gameArea: gameArea(name)))
    #expect(corpses == [SqmOffset(dx: 2, dy: 1)])
}

@Test(arguments: [
    // The same corpse after the loot ("You looted the complete 11 gold and 1 item."): no ring.
    "jogo-13.35.24", "jogo-13.35.22",
    // Fights with no corpse in sight, or corpses already looted ("You looted 3 corpses.").
    "jogo-13.28.44", "jogo-14.04.03", "jogo-14.04.45", "jogo-14.04.47", "jogo-14.05.01",
    "jogo-14.05.27", "jogo-14.05.40",
])
func findsNoCorpseWithoutRing(name: String) throws {
    let corpses = try #require(CorpseReader.read(image: try fixture(name), gameArea: gameArea(name)))
    #expect(corpses.isEmpty)
}
