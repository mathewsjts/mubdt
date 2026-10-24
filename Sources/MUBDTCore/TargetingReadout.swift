import CoreGraphics
import Foundation

/// Everything the Targeting reads in one capture, with where it was read: the Calibração draws it
/// over the capture and "Salvar diagnóstico" writes it down. All areas are in captured pixels.
public struct TargetingReadout: Equatable, Sendable {
    /// Nil when the Battle List wasn't found.
    public var battleList: BattleListReading?
    /// Nil when the row of dots wasn't found (not a Monk, or the bar is hidden).
    public var harmony: HarmonyReading?
    /// The Área do jogo the Criaturas and corpses were read in; nil when it isn't calibrated.
    public var gameArea: CGRect?
    /// Nil without the Área do jogo.
    public var creatures: CreatureReading?
    /// Corpos com loot, nearest first; nil without the Área do jogo.
    public var corpses: [SqmOffset]?

    public init(battleList: BattleListReading? = nil, harmony: HarmonyReading? = nil, gameArea: CGRect? = nil, creatures: CreatureReading? = nil, corpses: [SqmOffset]? = nil) {
        self.battleList = battleList
        self.harmony = harmony
        self.gameArea = gameArea
        self.creatures = creatures
        self.corpses = corpses
    }

    /// Reads the capture the way the Targeting does: the Battle List and the Harmonia in the areas
    /// selected by hand when there are any, else found in the whole window.
    /// - Parameter gameArea: the Área do jogo in captured pixels.
    public static func read(image: CGImage, gameArea: CGRect? = nil, battleListArea: CGRect? = nil, harmonyArea: CGRect? = nil) -> TargetingReadout {
        TargetingReadout(
            battleList: BattleListReader.read(image: image, area: battleListArea),
            harmony: HarmonyReader.read(image: image, area: harmonyArea),
            gameArea: gameArea,
            creatures: gameArea.flatMap { CreatureReader.read(image: image, gameArea: $0) },
            corpses: gameArea.flatMap { CorpseReader.read(image: image, gameArea: $0) }
        )
    }

    /// The square of `sqm` (relative to the character) in captured pixels; nil without the Área do jogo.
    public func rect(of sqm: SqmOffset) -> CGRect? {
        guard let gameArea else { return nil }
        let grid = GameGrid(area: gameArea)
        let center = grid.center(of: sqm)
        let height = gameArea.height / Double(GameGrid.rows)
        return CGRect(x: center.x - grid.tile / 2, y: center.y - height / 2, width: grid.tile, height: height)
    }
}
