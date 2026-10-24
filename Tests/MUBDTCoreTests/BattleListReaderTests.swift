import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Entries of each Battle List, top first: HP (measured on the bars: fill over the 262 pixels
/// inside them) and whether the icon has the red frame of the Alvo. In "13.35.22" and "14.05.00"
/// the mouse is over a Criatura, which puts a black frame around its icon: not the Alvo. The
/// "hover" ones are frames the Targeting captured right after its own click, with Tibia still
/// drawing the mouse over the entry: the Alvo's red frame turns pink, a lone hover is light gray.
private let screenshots: [(name: String, entries: [(hp: Double, isAlvo: Bool)])] = [
    ("battle-list-alvo-com-hover", [(1, true)]),
    ("battle-list-hover-sem-alvo", [(1, false)]),
    ("battle-list-13.35.22", [(199.0 / 262, false)]),
    ("battle-list-14.04.03", [(165.0 / 262, true)]),
    ("battle-list-14.04.45", [(219.0 / 262, true), (1, false), (1, false), (1, false)]),
    ("battle-list-14.05.00", [(134.0 / 262, true), (1, false), (1, false), (1, false)]),
    ("battle-list-14.05.01", [(63.0 / 262, true), (1, false), (1, false), (1, false)]),
    ("battle-list-14.05.27", [(69.0 / 262, true), (1, false), (1, false)]),
    ("battle-list-14.05.40", [(209.0 / 262, true), (1, false)]),
]

@Test(arguments: screenshots.map { ($0.name, $0.entries.map(\.hp), $0.entries.map(\.isAlvo)) })
func readsEntriesInScreenshot(name: String, hp: [Double], isAlvo: [Bool]) throws {
    let reading = try #require(BattleListReader.read(image: try fixture(name)))
    try #require(reading.entries.count == hp.count)
    for (entry, expected) in zip(reading.entries, hp) {
        #expect(abs(entry.hp - expected) * 100 <= 2)
    }
    #expect(reading.entries.map(\.isAlvo) == isAlvo)
}

@Test func clicksOnEachEntry() throws {
    // In "14.04.45" (fixture pixels) the first icon is centered at (64, 178) and the first name at
    // (190, 173); one entry every 44 pixels down.
    let entries = try #require(BattleListReader.read(image: try fixture("battle-list-14.04.45"))).entries
    try #require(entries.count == 4)
    for (i, entry) in entries.enumerated() {
        let dy = CGFloat(44 * i)
        #expect(entry.rect.contains(CGPoint(x: 64, y: 178 + dy)))
        #expect(entry.rect.contains(CGPoint(x: 190, y: 173 + dy)))
    }
    for (above, below) in zip(entries, entries.dropFirst()) {
        #expect(above.rect.maxY <= below.rect.minY)
    }
}

@Test func readsEmptyBattleList() throws {
    // "13.28.44": the Battle List is open with no Criatura in it.
    let reading = try #require(BattleListReader.read(image: try fixture("battle-list-13.28.44")))
    #expect(reading.entries.isEmpty)
}

@Test func findsNothingWithoutBattleList() throws {
    #expect(BattleListReader.read(image: try fixture("sem-barras")) == nil)
    // The entries without the header above them.
    #expect(BattleListReader.read(image: try belowHeader("battle-list-14.04.45")) == nil)
}

@Test func readsBattleListWithoutRetina() throws {
    // The same window at half the pixels (each 2 × 2 block averaged): one window pixel per font
    // pixel.
    let retina = try #require(RGBABuffer(image: try fixture("battle-list-14.04.45"), rawColors: true))
    let w = retina.width / 2, h = retina.height / 2
    var bytes = [UInt8](repeating: 255, count: w * h * 4)
    for y in 0..<h {
        for x in 0..<w {
            let block = [retina.pixel(2 * x, 2 * y), retina.pixel(2 * x + 1, 2 * y), retina.pixel(2 * x, 2 * y + 1), retina.pixel(2 * x + 1, 2 * y + 1)]
            bytes[(y * w + x) * 4] = UInt8(block.map { Int($0.0) }.reduce(0, +) / 4)
            bytes[(y * w + x) * 4 + 1] = UInt8(block.map { Int($0.1) }.reduce(0, +) / 4)
            bytes[(y * w + x) * 4 + 2] = UInt8(block.map { Int($0.2) }.reduce(0, +) / 4)
        }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let image = try #require(CGImage(
        width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    ))

    let reading = try #require(BattleListReader.read(image: image))
    #expect(reading.entries.map(\.isAlvo) == [true, false, false, false])
    for (entry, hp) in zip(reading.entries, [219.0 / 262, 1, 1, 1]) {
        #expect(abs(entry.hp - hp) * 100 <= 2)
    }
}

@Test func readsAreaSelectedByHand() throws {
    // Without the header the Battle List isn't found, but an area dragged around the entries is
    // read as the Battle List.
    let image = try belowHeader("battle-list-14.04.45")
    let area = CGRect(x: 20, y: 60, width: 380, height: 300)
    let reading = try #require(BattleListReader.read(image: image, area: area))
    #expect(reading.area == area)
    #expect(reading.entries.map(\.isAlvo) == [true, false, false, false])
    #expect(abs(try #require(reading.entries.first).hp - 219.0 / 262) * 100 <= 2)
}

@Test func readsGivenAreaInWindowPixels() throws {
    let image = try fixture("battle-list-14.04.45")
    let found = try #require(BattleListReader.read(image: image))
    // The area found, given back in the next frame; and an area around the entries only.
    #expect(BattleListReader.read(image: image, area: found.area) == found)
    let entries = try #require(BattleListReader.read(image: image, area: CGRect(x: 30, y: 140, width: 370, height: 300)))
    #expect(entries.entries == found.entries)
}

@Test func findsNothingInAreaOutsideTheWindow() throws {
    let image = try fixture("battle-list-14.04.45")
    #expect(BattleListReader.read(image: image, area: CGRect(x: 1000, y: 1000, width: 300, height: 300)) == nil)
}

@Test func anEntryCutByTheBottomOfTheImageIsNotRead() throws {
    // The top strip of "13.35.22" ends right below the name of the first entry, at the top of
    // its HP bar; looking for the rest of the bar read past the last row and crashed.
    let reading = try #require(BattleListReader.read(image: try fixture("harmonia-13.35.22")))
    #expect(reading.entries.isEmpty)
}

/// A Battle List fixture from below its header (at y 36…58), with the entries only.
private func belowHeader(_ name: String) throws -> CGImage {
    let image = try fixture(name)
    return try #require(image.cropping(to: CGRect(x: 0, y: 70, width: image.width, height: image.height - 70)))
}
