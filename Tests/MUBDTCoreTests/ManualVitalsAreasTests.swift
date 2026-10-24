import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

private let hpArea = CGRect(x: 374, y: 152, width: 1243, height: 24)
private let manaArea = CGRect(x: 1630, y: 152, width: 1242, height: 24)

@Test func oldConfigWithoutManualBarsOpensWithAutomaticDetection() throws {
    let old = #"{"minimapRect":[[10,20],[100,100]],"tickInterval":0.3}"#
    let config = try JSONDecoder().decode(BotConfig.self, from: Data(old.utf8))
    #expect(config.vitalsAreas == nil)
    #expect(config.tickInterval == 0.3)
}

@Test func manualBarsSurviveSaving() throws {
    var config = BotConfig()
    config.vitalsAreas = VitalsAreas(hp: hpArea, mana: manaArea)
    let decoded = try JSONDecoder().decode(BotConfig.self, from: JSONEncoder().encode(config))
    #expect(decoded.vitalsAreas == VitalsAreas(hp: hpArea, mana: manaArea))
}

@Test func selectingHPThenManaWithoutDetectionGivesBothBars() {
    var selection = ManualBarsSelection()
    #expect(selection.select(.hp, hpArea, current: nil) == nil)
    #expect(selection.pending(.hp) == hpArea)
    #expect(selection.select(.mana, manaArea, current: nil) == VitalsAreas(hp: hpArea, mana: manaArea))
    #expect(selection.pending(.hp) == nil)
}

@Test func selectingOneBarKeepsTheOtherFromTheAreasInUse() {
    var selection = ManualBarsSelection()
    let detected = VitalsAreas(hp: hpArea, mana: manaArea)
    let dragged = CGRect(x: 1600, y: 150, width: 1300, height: 28)
    #expect(selection.select(.mana, dragged, current: detected) == VitalsAreas(hp: hpArea, mana: dragged))
    #expect(selection.pending(.mana) == nil)
}

@Test func diagnosticsShowDetectedReadingAndAreas() {
    let reading = VitalsReading(hp: 0.957, mana: 1, areas: VitalsAreas(hp: hpArea, mana: manaArea))
    #expect(VitalsDiagnostics.lines(reading: reading, manualAreas: nil) == [
        "vitals: hp=95.7% mana=100.0% source=auto",
        "vitalsAreas(px): hp=374,152 1243x24 mana=1630,152 1242x24",
    ])
}

@Test func diagnosticsShowManualAreasEvenWhenTheyCannotBeRead() {
    let manual = VitalsAreas(hp: hpArea, mana: manaArea)
    #expect(VitalsDiagnostics.lines(reading: nil, manualAreas: manual) == [
        "vitals: nil (barras não encontradas) source=manual",
        "vitalsAreas(px): hp=374,152 1243x24 mana=1630,152 1242x24",
    ])
}

@Test func diagnosticsShowNoAreasWhenDetectionFails() {
    #expect(VitalsDiagnostics.lines(reading: nil, manualAreas: nil) == [
        "vitals: nil (barras não encontradas) source=auto",
        "vitalsAreas(px): nil",
    ])
}
