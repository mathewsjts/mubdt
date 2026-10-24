import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// The Área do jogo of the "jogo-…" fixtures, in fixture pixels. The window captures show it at
/// (663, 259, 1920, 1408), 15×11 sqm of 128 px; each fixture is a crop of the capture around the
/// Criaturas, so its Área do jogo starts at the capture's minus the crop's origin.
func gameArea(_ fixture: String) -> CGRect {
    let crop: [String: CGPoint] = [
        "jogo-13.28.44": CGPoint(x: 1300, y: 700),
        "jogo-13.35.22": CGPoint(x: 1400, y: 780),
        "jogo-14.04.03": CGPoint(x: 1400, y: 650),
        "jogo-14.04.45": CGPoint(x: 1450, y: 440),
        "jogo-14.04.47": CGPoint(x: 1450, y: 580),
        "jogo-14.05.01": CGPoint(x: 1450, y: 640),
        "jogo-14.05.27": CGPoint(x: 1300, y: 680),
        "jogo-14.05.40": CGPoint(x: 1300, y: 800),
        // Partial captures, not crops of a window capture: placed by the character's bar.
        "jogo-13.35.20": CGPoint(x: 1438, y: 740),
        "jogo-13.35.24": CGPoint(x: 1488, y: 804),
    ]
    let origin = crop[fixture]!
    return CGRect(x: 663 - origin.x, y: 259 - origin.y, width: 1920, height: 1408)
}

private func sqm(_ dx: Int, _ dy: Int) -> SqmOffset { SqmOffset(dx: dx, dy: dy) }

@Test func readsNoCreatureWithOnlyTheCharacter() throws {
    // The character's own bar, with the Mana bar under it, is the only bar on screen.
    let name = "jogo-13.28.44"
    let reading = try #require(CreatureReader.read(image: try fixture(name), gameArea: gameArea(name)))
    #expect(reading.creatures.isEmpty)
    #expect(reading.target == nil)
}

/// Criaturas and Alvo measured in each capture (see `.scratch/targeting/capturas.md`), nearest
/// first.
private let screenshots: [(name: String, creatures: [SqmOffset], target: SqmOffset?)] = [
    // Footman to the south, halfway into a step to the east, under the black square of the
    // mouse hover: not the Alvo.
    ("jogo-13.35.22", [sqm(0, 1)], nil),
    // Footman adjacent to the north, marked as Alvo.
    ("jogo-14.04.03", [sqm(0, -1)], sqm(0, -1)),
    // Skeleton (Alvo) to the east, Footman to the south, Ghost and the other Footman 3 sqm away.
    ("jogo-14.04.45", [sqm(1, 0), sqm(0, 1), sqm(1, -3), sqm(0, 3)], sqm(1, 0)),
    // Skeleton (Alvo) to the northeast, Footman to the south, Ghost (under the hover) and the
    // other Footman 2 sqm away.
    ("jogo-14.04.47", [sqm(1, -1), sqm(0, 1), sqm(0, -2), sqm(1, 2)], sqm(1, -1)),
    // Skeleton (Alvo, red HP bar) to the east and Ghost to the northeast; the crop leaves out
    // the two Footmen farther east.
    ("jogo-14.05.01", [sqm(1, -1), sqm(1, 0)], sqm(1, 0)),
    // Ghost (Alvo) to the north between two Footmen: three Criaturas around the character.
    ("jogo-14.05.27", [sqm(-1, -1), sqm(0, -1), sqm(1, -1)], sqm(0, -1)),
    // Footman (Alvo) to the west, the other Footman to the south; corpses around.
    ("jogo-14.05.40", [sqm(-1, 0), sqm(0, 1)], sqm(-1, 0)),
    // Partial captures: Footman under the character, then to the southeast.
    ("jogo-13.35.20", [sqm(0, 1)], nil),
    ("jogo-13.35.24", [sqm(1, 1)], nil),
]

@Test(arguments: screenshots)
func readsCreaturesInScreenshot(name: String, creatures: [SqmOffset], target: SqmOffset?) throws {
    let reading = try #require(CreatureReader.read(image: try fixture(name), gameArea: gameArea(name)))
    #expect(reading.creatures == creatures)
    #expect(reading.target == target)
}

/// "jogo-13.28.44" (no Criatura) with the rows `rows` of the character's bars copied 2 sqm east.
private func characterBarsCopied(rows: ClosedRange<Int>) throws -> CGImage {
    let image = try fixture("jogo-13.28.44")
    // The character's bars, in the fixture: HP from y 150 to 158, Mana from 158 to 166.
    let source = CGRect(x: 258, y: rows.lowerBound, width: 70, height: rows.count)
    let bars = try #require(image.cropping(to: source))
    let space = try #require(image.colorSpace)
    let ctx = try #require(CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let copy = source.offsetBy(dx: 256, dy: 0)
    ctx.draw(bars, in: CGRect(x: copy.minX, y: CGFloat(image.height) - copy.maxY, width: copy.width, height: copy.height))
    return try #require(ctx.makeImage())
}

@Test func barsWithManaUnderThemAreTheCharacters() throws {
    let image = try characterBarsCopied(rows: 147...166)
    let reading = try #require(CreatureReader.read(image: image, gameArea: gameArea("jogo-13.28.44")))
    #expect(reading.creatures.isEmpty)
}

@Test func barWithoutManaIsACreature() throws {
    let image = try characterBarsCopied(rows: 147...158)
    let reading = try #require(CreatureReader.read(image: image, gameArea: gameArea("jogo-13.28.44")))
    #expect(reading.creatures == [sqm(2, 0)])
}

@Test func readsNothingOutOfTheImage() throws {
    let image = try fixture("jogo-13.28.44")
    let away = CGRect(x: image.width + 10, y: 0, width: 1920, height: 1408)
    #expect(CreatureReader.read(image: image, gameArea: away) == nil)
}
