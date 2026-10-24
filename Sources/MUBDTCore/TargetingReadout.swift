import CoreGraphics
import Foundation

/// Where the Targeting reads, in captured pixels: the Área do jogo, and the Battle List and the
/// Harmonia when selected by hand.
public struct TargetingAreas: Equatable, Sendable {
    /// The Área do jogo (15×11 sqm); nil while it isn't calibrated.
    public var game: CGRect?
    /// The Battle List selected by hand; nil to find it in the whole window.
    public var battleList: CGRect?
    /// The Harmonia selected by hand; nil to find it in the whole window.
    public var harmony: CGRect?

    public init(game: CGRect? = nil, battleList: CGRect? = nil, harmony: CGRect? = nil) {
        self.game = game
        self.battleList = battleList
        self.harmony = harmony
    }

    /// The areas of `config` for `frame`: the Área do jogo is calibrated in window points, the
    /// areas selected by hand are saved in captured pixels.
    public init(config: BotConfig, frame: CapturedFrame) {
        self.init(game: config.gameRect.map { frame.pixelRect(forPoints: $0) },
                  battleList: config.targeting.battleListArea,
                  harmony: config.targeting.harmonyArea)
    }
}

/// Everything the Targeting reads in one capture, with where it was read: the Targeting decides
/// on it, the Calibração draws it over the capture, and "Salvar diagnóstico" and `mubdt-cli
/// targeting` write it down. All areas are in captured pixels.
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

    /// Reads the capture: the Battle List and the Harmonia in the areas selected by hand when
    /// there are any, else found in the whole window.
    public static func read(image: CGImage, areas: TargetingAreas) -> TargetingReadout {
        read(image: image, gameArea: areas.game,
             battleList: { BattleListReader.read(image: image, area: areas.battleList) },
             harmony: { HarmonyReader.read(image: image, area: areas.harmony) })
    }

    /// Reads the capture with the Battle List and the Harmonia found the caller's way (the
    /// Targeting remembers where they were in earlier frames).
    static func read(image: CGImage, gameArea: CGRect?, battleList: () -> BattleListReading?, harmony: () -> HarmonyReading?) -> TargetingReadout {
        TargetingReadout(
            battleList: battleList(),
            harmony: harmony(),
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
