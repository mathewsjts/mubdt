import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// HP shown in each screenshot (Mana 60/60 in all), from green down to red. In "23.24.33" the
/// "77/155" text crosses the end of the fill.
private let screenshots: [(name: String, hp: Double)] = [
    ("barras-23.22.32", 148.0 / 155), // verde
    ("barras-23.22.35", 133.0 / 155), // verde-amarelado
    ("barras-23.22.39", 136.0 / 155), // verde-amarelado
    ("barras-23.23.56", 128.0 / 155), // verde-amarelado
    ("barras-23.24.33", 77.0 / 155), // amarelo
    ("barras-23.24.38", 29.0 / 155), // vermelho
]

@Test(arguments: screenshots)
func readsBarsInScreenshot(name: String, hp: Double) throws {
    let reading = try #require(VitalsReader.read(image: try fixture(name)))
    #expect(abs(reading.hp - hp) * 100 <= 1)
    #expect(abs(reading.mana - 1) * 100 <= 1)
}

/// `image` with `rect` (top-left origin pixels) painted with the dark gray background of an
/// empty bar.
private func emptying(_ rect: CGRect, of image: CGImage) throws -> CGImage {
    let space = try #require(image.colorSpace)
    let ctx = try #require(CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    ctx.setFillColor(gray: 40.0 / 255, alpha: 1)
    ctx.fill(CGRect(x: rect.minX, y: CGFloat(image.height) - rect.maxY, width: rect.width, height: rect.height))
    return try #require(ctx.makeImage())
}

@Test func readsPartialManaInScreenshot() throws {
    // HP 102/155 and Mana 36/60: the Mana fills from the right end of its bar.
    let reading = try #require(VitalsReader.read(image: try fixture("barras-mana-parcial")))
    #expect(abs(reading.hp - 102.0 / 155) * 100 <= 1)
    #expect(abs(reading.mana - 36.0 / 60) * 100 <= 1)
}

@Test func readsPartialMana() throws {
    // The Mana empties from the left end of its bar: empty its left 30% by hand.
    let image = try fixture("barras-23.22.32")
    let mana = try #require(VitalsReader.read(image: image)).areas.mana
    let empty = CGRect(x: mana.minX, y: mana.minY, width: mana.width * 0.3, height: mana.height)
    let edited = try emptying(empty, of: image)

    let reading = try #require(VitalsReader.read(image: edited))
    #expect(reading.areas.mana == mana)
    #expect(abs(reading.mana - 0.7) * 100 <= 1)
    #expect(abs(reading.hp - 148.0 / 155) * 100 <= 1)
}

@Test(arguments: screenshots)
func findsBarsWithManaEmpty(name: String, hp: Double) throws {
    // With no Mana there is no blue band: the bars are found from the HP bar and its twin.
    let image = try fixture(name)
    let found = try #require(VitalsReader.read(image: image)).areas
    let edited = try emptying(found.mana, of: image)

    let reading = try #require(VitalsReader.read(image: edited))
    #expect(reading.areas == found)
    #expect(reading.mana == 0)
    #expect(abs(reading.hp - hp) * 100 <= 1)
}

@Test func findsBarsWithManaEmptyAboveABlueButton() throws {
    // A blue button of the side panel ("painel-azul", 2 rows of the window below the bars) is
    // framed like two small twin bars; with no Mana, it's the first blue band found.
    let bars = try fixture("barras-23.24.38"), button = try fixture("painel-azul")
    let space = try #require(bars.colorSpace)
    let height = 320
    let ctx = try #require(CGContext(
        data: nil, width: bars.width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    ctx.setFillColor(gray: 20.0 / 255, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: bars.width, height: height))
    // Where each crop was in the window: bars from y 100, the button at 3300, 360.
    ctx.draw(bars, in: CGRect(x: 0, y: height - bars.height, width: bars.width, height: bars.height))
    ctx.draw(button, in: CGRect(x: 3300, y: height - 260 - button.height, width: button.width, height: button.height))
    let window = try #require(ctx.makeImage())
    let found = try #require(VitalsReader.read(image: window)).areas

    let reading = try #require(VitalsReader.read(image: try emptying(found.mana, of: window)))
    #expect(reading.areas == found)
    #expect(reading.mana == 0)
    #expect(abs(reading.hp - 29.0 / 155) * 100 <= 1)
}

@Test func findsNothingWithoutBars() throws {
    #expect(VitalsReader.read(image: try fixture("sem-barras")) == nil)
}

@Test func readsGivenAreas() throws {
    let image = try fixture("barras-23.24.33")
    let found = try #require(VitalsReader.read(image: image)).areas
    // Swapped on purpose: HP is read from the full Mana bar and Mana from the half-empty HP bar.
    let swapped = VitalsAreas(hp: found.mana, mana: found.hp)
    let reading = try #require(VitalsReader.read(image: image, areas: swapped))
    #expect(reading.areas == swapped)
    #expect(abs(reading.hp - 1) * 100 <= 1)
    #expect(abs(reading.mana - 77.0 / 155) * 100 <= 1)
}

@Test func readsBarsSelectedRoughlyByHand() throws {
    // A selection dragged by hand overshoots into the frame around the bars (and the icons to
    // the right of the Mana bar); it's read as the bar it covers.
    let image = try fixture("barras-23.24.33")
    let found = try #require(VitalsReader.read(image: image)).areas
    let rough = VitalsAreas(hp: found.hp.insetBy(dx: -30, dy: -4).offsetBy(dx: 10, dy: 0), mana: found.mana.insetBy(dx: -30, dy: -4).offsetBy(dx: 15, dy: 2))
    let reading = try #require(VitalsReader.read(image: image, areas: rough))
    #expect(abs(reading.hp - 77.0 / 155) * 100 <= 1)
    #expect(abs(reading.mana - 1) * 100 <= 1)
    #expect(reading.areas.hp.minX == found.hp.minX && reading.areas.hp.maxX == found.hp.maxX)
    #expect(reading.areas.mana.minX == found.mana.minX && reading.areas.mana.maxX == found.mana.maxX)
}

@Test func rejectsGivenAreasAwayFromTheBars() throws {
    // Areas cached from an earlier frame that are no longer on the bars (window resized, menu or
    // login screen over them) must not produce a reading.
    let image = try fixture("barras-23.22.32")
    let found = try #require(VitalsReader.read(image: image)).areas
    for dy in [-40.0, 40.0] {
        let moved = VitalsAreas(hp: found.hp.offsetBy(dx: 0, dy: dy), mana: found.mana.offsetBy(dx: 0, dy: dy))
        #expect(VitalsReader.read(image: image, areas: moved) == nil)
    }
    let gameView = VitalsAreas(hp: CGRect(x: 20, y: 60, width: 250, height: 24), mana: CGRect(x: 300, y: 60, width: 250, height: 24))
    #expect(VitalsReader.read(image: try fixture("sem-barras"), areas: gameView) == nil)
}
