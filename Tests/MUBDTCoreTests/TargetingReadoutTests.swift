import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

// What the Calibração shows and "Salvar diagnóstico" saves of the Targeting's readings.

@Test func readsTheBattleListAndTheHarmoniaFoundOnTheirOwn() throws {
    let readout = TargetingReadout.read(image: try fixture("battle-list-13.35.22"), areas: TargetingAreas())
    #expect(readout.battleList?.entries.count == 1)
    #expect(readout.creatures == nil)
    #expect(readout.corpses == nil)

    #expect(TargetingReadout.read(image: try fixture("harmonia-13.28.44"), areas: TargetingAreas()).harmony?.harmony == 2)
}

@Test func readsCreaturesAndCorpsesOnlyWithTheGameArea() throws {
    let name = "jogo-14.04.03"
    let readout = TargetingReadout.read(image: try fixture(name), areas: TargetingAreas(game: gameArea(name)))
    #expect(readout.creatures?.creatures == [SqmOffset(dx: 0, dy: -1)])
    #expect(readout.creatures?.alvo == SqmOffset(dx: 0, dy: -1))
    #expect(readout.corpses != nil)
}

@Test func usesTheHarmoniaSelectedByHand() throws {
    let image = try fixture("harmonia-13.35.22")
    let found = try #require(HarmonyReader.read(image: image)).area
    // A rough selection around the dots reads them; one away from them reads nothing.
    let rough = found.insetBy(dx: -10, dy: -6)
    #expect(TargetingReadout.read(image: image, areas: TargetingAreas(harmony: rough)).harmony?.harmony == 5)
    let elsewhere = CGRect(x: 0, y: CGFloat(image.height) - 40, width: 200, height: 40)
    #expect(TargetingReadout.read(image: image, areas: TargetingAreas(harmony: elsewhere)).harmony == nil)
}

@Test func usesTheBattleListSelectedByHand() throws {
    let list = try fixture("battle-list-13.35.22")
    let window = try #require(BattleListReader.read(image: list)).area
    #expect(TargetingReadout.read(image: list, areas: TargetingAreas(battleList: window.insetBy(dx: -4, dy: -4))).battleList?.entries.count == 1)
}

@Test func placesASqmInTheGameArea() {
    // 15×11 sqm of 128 px: the character is on the 8th column and the 6th row.
    let readout = TargetingReadout(gameArea: CGRect(x: 663, y: 259, width: 1920, height: 1408))
    #expect(readout.rect(of: SqmOffset(dx: 0, dy: 0)) == CGRect(x: 663 + 7 * 128, y: 259 + 5 * 128, width: 128, height: 128))
    #expect(readout.rect(of: SqmOffset(dx: -7, dy: -5)) == CGRect(x: 663, y: 259, width: 128, height: 128))
    #expect(TargetingReadout().rect(of: SqmOffset(dx: 0, dy: 0)) == nil)
}

// MARK: - Salvar diagnóstico

@Test func diagnosticsListEveryReadingWithItsArea() {
    let readout = TargetingReadout(
        battleList: BattleListReading(entries: [
            BattleListEntry(rect: CGRect(x: 3240, y: 140, width: 330, height: 42), hp: 1, isAlvo: false),
            BattleListEntry(rect: CGRect(x: 3240, y: 184, width: 330, height: 42), hp: 0.455, isAlvo: true),
        ], area: CGRect(x: 3220, y: 40, width: 380, height: 600)),
        harmony: HarmonyReading(harmony: 3, area: CGRect(x: 1756, y: 78, width: 142, height: 22)),
        gameArea: CGRect(x: 663, y: 259, width: 1920, height: 1408),
        creatures: CreatureReading(creatures: [SqmOffset(dx: 1, dy: 0), SqmOffset(dx: 0, dy: 3)], alvo: SqmOffset(dx: 1, dy: 0)),
        corpses: [SqmOffset(dx: 2, dy: 1)]
    )
    #expect(TargetingDiagnostics.lines(readout, areas: TargetingAreas(harmony: .zero)) == [
        "battleList: 2 entradas source=auto area(px)=3220,40 380x600",
        "  1. hp=100.0% rect=3240,140 330x42",
        "  2. hp=45.5% alvo rect=3240,184 330x42",
        "harmonia: 3/5 source=manual area(px)=1756,78 142x22",
        "gameArea(px): 663,259 1920x1408",
        "criaturas: (1, 0) (0, 3) alvo=(1, 0)",
        "corpos: (2, 1)",
    ])
}

@Test func diagnosticsSayWhatWasNotFound() {
    #expect(TargetingDiagnostics.lines(TargetingReadout(), areas: TargetingAreas(battleList: .zero)) == [
        "battleList: nil (não encontrada) source=manual",
        "harmonia: nil (não encontrada) source=auto",
        "gameArea(px): nil",
        "criaturas: nil (sem Área do jogo)",
        "corpos: nil (sem Área do jogo)",
    ])
    let empty = TargetingReadout(gameArea: CGRect(x: 0, y: 0, width: 1920, height: 1408), creatures: CreatureReading(creatures: [], alvo: nil), corpses: [])
    #expect(TargetingDiagnostics.lines(empty, areas: TargetingAreas()).suffix(2) == [
        "criaturas: nenhuma alvo=nil",
        "corpos: nenhum",
    ])
}
