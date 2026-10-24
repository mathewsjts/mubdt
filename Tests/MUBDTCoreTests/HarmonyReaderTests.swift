import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Harmonia shown in each screenshot: the dots next to the experience bar, full from the left.
private let screenshots: [(name: String, harmony: Int)] = [
    ("harmonia-13.28.44", 2),
    ("harmonia-13.35.22", 5),
]

@Test(arguments: screenshots)
func readsHarmonyInScreenshot(name: String, harmony: Int) throws {
    let reading = try #require(HarmonyReader.read(image: try fixture(name)))
    #expect(reading.harmony == harmony)
}

@Test func readsNoHarmony() throws {
    // The HP and Mana fixtures, from the day before, show the row with every dot empty.
    let reading = try #require(HarmonyReader.read(image: try fixture("barras-23.22.32")))
    #expect(reading.harmony == 0)
}

@Test func findsNothingWithoutTheRow() throws {
    #expect(HarmonyReader.read(image: try fixture("sem-barras")) == nil)
    // The top of the window above the row: HP and Mana bars, Battle List icons, XP Boost.
    let image = try fixture("harmonia-13.28.44")
    let found = try #require(HarmonyReader.read(image: image)).area
    let above = try #require(image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: Int(found.minY) - 2)))
    #expect(HarmonyReader.read(image: above) == nil)
}

/// The "13.35.22" strip (Harmonia 5) on a taller canvas, with the row of "13.28.44" (Harmonia 2)
/// copied below it at `copy` (top-left origin), and where that copied row is.
private func twoRows(copy: CGPoint) throws -> (image: CGImage, copied: CGRect) {
    let five = try fixture("harmonia-13.35.22"), two = try fixture("harmonia-13.28.44")
    let row = try #require(HarmonyReader.read(image: two)).area
    let tile = try #require(two.cropping(to: row.insetBy(dx: -6, dy: -6)))
    let space = try #require(five.colorSpace)
    let height = five.height + 120
    let ctx = try #require(CGContext(
        data: nil, width: five.width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.interpolationQuality = .none
    ctx.setFillColor(gray: 70.0 / 255, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: five.width, height: height))
    ctx.draw(five, in: CGRect(x: 0, y: height - five.height, width: five.width, height: five.height))
    ctx.draw(tile, in: CGRect(x: copy.x, y: CGFloat(height) - copy.y - CGFloat(tile.height), width: CGFloat(tile.width), height: CGFloat(tile.height)))
    let copied = CGRect(x: copy.x + 6, y: copy.y + 6, width: row.width, height: row.height)
    return (try #require(ctx.makeImage()), copied)
}

@Test func readsGivenArea() throws {
    let (image, copied) = try twoRows(copy: CGPoint(x: 400, y: 190))
    #expect(try #require(HarmonyReader.read(image: image)).harmony == 5)

    let reading = try #require(HarmonyReader.read(image: image, area: copied))
    #expect(reading.harmony == 2)
    #expect(reading.area == copied)
}

@Test func readsRowSelectedRoughlyByHand() throws {
    // A selection dragged by hand overshoots the row or cuts through the dots at its ends.
    let (image, copied) = try twoRows(copy: CGPoint(x: 400, y: 190))
    for rough in [copied.insetBy(dx: -20, dy: -8).offsetBy(dx: 6, dy: 3), copied.insetBy(dx: 8, dy: 6)] {
        let reading = try #require(HarmonyReader.read(image: image, area: rough))
        #expect(reading.harmony == 2)
        #expect(reading.area == copied)
    }
}

@Test func rejectsGivenAreaAwayFromTheRow() throws {
    // An area cached from an earlier frame that no longer covers the row (window resized, menu
    // over it) must not produce a reading.
    let (image, copied) = try twoRows(copy: CGPoint(x: 400, y: 190))
    #expect(HarmonyReader.read(image: image, area: copied.offsetBy(dx: 0, dy: 50)) == nil)
    #expect(HarmonyReader.read(image: image, area: copied.offsetBy(dx: 300, dy: 0)) == nil)
}
