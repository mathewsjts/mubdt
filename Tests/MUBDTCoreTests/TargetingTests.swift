import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

// MARK: - Configuração

@Test func oldConfigWithoutTargetingOpensWithDefaults() throws {
    let old = #"{"minimapRect":[[10,20],[100,100]],"healer":{"spellCooldown":1.5}}"#
    let config = try JSONDecoder().decode(BotConfig.self, from: Data(old.utf8))
    let t = config.targeting
    #expect(t.rules.isEmpty)
    #expect(t.attackCooldown == 2)
    #expect(t.noDamageTimeout == 10 && t.ignoredDuration == 60)
    #expect(t.quickLootHotkey == "r")
    #expect(t.turnKeys == TurnKeys(north: "shift+w", east: "shift+d", south: "shift+s", west: "shift+a"))
    #expect(t.corpseRadius == 4 && t.corpseAttempts == 3)
    #expect(t.interval == 0.2)
    #expect(t.battleListArea == nil && t.harmonyArea == nil)
    #expect(config.healer.spellCooldown == 1.5)
}

@Test func targetingConfigWithMissingFieldsKeepsTheDefaults() throws {
    let partial = #"{"targeting":{"noDamageTimeout":7,"turnKeys":{"north":"up"},"rules":[{"hotkey":"4","area":"aoRedor","minCreatures":3},{"hotkey":"5","minHarmony":5}]}}"#
    let t = try JSONDecoder().decode(BotConfig.self, from: Data(partial.utf8)).targeting
    #expect(t.noDamageTimeout == 7 && t.ignoredDuration == 60 && t.attackCooldown == 2)
    #expect(t.turnKeys == TurnKeys(north: "up"))
    #expect(t.rules.count == 2)
    let around = t.rules[0], spender = t.rules[1]
    #expect(around.enabled && around.hotkey == "4" && around.area == .aoRedor && around.minCreatures == 3)
    #expect(around.minMana == nil && around.minHarmony == nil && around.cooldown == 2)
    #expect(spender.area == .alvo && spender.minCreatures == 1 && spender.minHarmony == 5)
}

@Test func targetingConfigSurvivesSaving() throws {
    var config = BotConfig()
    config.targeting.rules = [
        AttackRule(hotkey: "4", area: .aoRedor, minCreatures: 3, minMana: 20, cooldown: 4),
        AttackRule(enabled: false, hotkey: "5", area: .direcional, minHarmony: 5),
    ]
    config.targeting.attackCooldown = 1.8
    config.targeting.quickLootHotkey = "shift+r"
    config.targeting.battleListArea = CGRect(x: 2860, y: 110, width: 430, height: 460)
    config.targeting.harmonyArea = CGRect(x: 1756, y: 216, width: 143, height: 24)
    let decoded = try JSONDecoder().decode(BotConfig.self, from: JSONEncoder().encode(config))
    #expect(decoded.targeting == config.targeting)
}

@Test func attackRuleSummaryForTheLog() {
    #expect(AttackRule(hotkey: "1").summary == "Alvo")
    #expect(AttackRule(hotkey: "4", area: .aoRedor, minCreatures: 3, minMana: 20).summary == "Ao redor ≥ 3 com Mana ≥ 20%")
    #expect(AttackRule(hotkey: "5", area: .direcional, minCreatures: 2, minHarmony: 5).summary == "Direcional ≥ 2 com Harmonia ≥ 5")
}

// MARK: - Decisão

/// Records the keys and clicks the Targeting sends instead of sending them to the system.
private final class FakeInput {
    /// "key r", "click 2" (the Battle List row clicked) or "click (x, y)", in order.
    var events: [String] = []

    func press(_ hotkey: String) -> Bool {
        events.append("key \(hotkey)")
        return true
    }

    func click(_ point: CGPoint) -> Bool {
        if let row = rows.firstIndex(where: { $0.contains(point) }) {
            events.append("click \(row)")
        } else {
            events.append("click (\(Int(point.x)), \(Int(point.y)))")
        }
        return true
    }

    var keys: [String] { events.filter { $0.hasPrefix("key ") }.map { String($0.dropFirst(4)) } }
    var clicks: [String] { events.filter { $0.hasPrefix("click ") } }
}

private final class FakeClock {
    var now = Date(timeIntervalSince1970: 1_000)

    func advance(_ seconds: TimeInterval) { now += seconds }
}

/// Clickable rectangles of the Battle List rows, top to bottom.
private let rows = (0..<8).map { CGRect(x: 2870, y: 150 + Double($0) * 44, width: 400, height: 40) }

/// A Battle List entry on row `row`, HP in percent.
private func entry(_ row: Int, hp: Double = 100, alvo: Bool = false) -> BattleListEntry {
    BattleListEntry(rect: rows[row], hp: hp / 100, isAlvo: alvo)
}

private func battleList(_ entries: [BattleListEntry]) -> BattleListReading {
    BattleListReading(entries: entries, area: CGRect(x: 2860, y: 110, width: 430, height: 460))
}

/// A reading of only the Battle List.
private func onlyTheBattleList(_ entries: [BattleListEntry]) -> TargetingReading {
    TargetingReading(readout: TargetingReadout(battleList: battleList(entries)))
}

/// A decision step with fake input and clock, and the rules in priority order.
private func makeTargeting(_ rules: [AttackRule] = []) -> (TargetingDecision, FakeInput, FakeClock, TargetingConfig) {
    let input = FakeInput(), clock = FakeClock()
    var config = TargetingConfig()
    config.rules = rules
    let decision = TargetingDecision(keyboard: input.press, mouse: input.click, clock: { clock.now })
    return (decision, input, clock, config)
}

@Test func withoutTheBattleListNothingIsDoneAndItIsNotBusy() {
    var (targeting, input, _, config) = makeTargeting([AttackRule(hotkey: "1")])
    let reading = TargetingReading(readout: TargetingReadout(creatures: CreatureReading(creatures: [SqmOffset(dx: 1, dy: 0)], alvo: SqmOffset(dx: 1, dy: 0))))
    let status = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(input.events.isEmpty)
    #expect(status.message == "Battle List não encontrada")
    #expect(!status.busy)
    #expect(status.actions.isEmpty)
}

@Test func withoutAnAlvoItClicksTheFirstEntryOfTheBattleList() {
    var (targeting, input, _, config) = makeTargeting()
    let status = targeting.step(reading: onlyTheBattleList([entry(0, hp: 40), entry(1), entry(2)]), tibiaFocused: true, config: config)
    #expect(input.events == ["click 0"])
    #expect(status.actions == [.attacked(row: 0)])
    #expect(status.message == "Escolhendo Alvo")
    #expect(status.busy)
}

@Test func withTheAlvoSquareOnScreenItNeverClicksAgainEvenIfTheBattleListMissesTheMark() {
    // Clicking the Alvo's entry again would stop the attack (and attack/stop/attack looks like a
    // bot): the red square on screen is enough to know the click took.
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: onlyTheBattleList([entry(0)]), tibiaFocused: true, config: config)
    let marked = TargetingReading(readout: TargetingReadout(
        battleList: battleList([entry(0)]),
        creatures: CreatureReading(creatures: [SqmOffset(dx: 1, dy: 0)], alvo: SqmOffset(dx: 1, dy: 0))))
    for _ in 0..<10 {
        clock.advance(1)
        let status = targeting.step(reading: marked, tibiaFocused: true, config: config)
        #expect(status.busy)
    }
    #expect(input.clicks == ["click 0"])
}

@Test func withTibiaOutOfFocusNothingIsDoneButItStaysBusy() {
    var (targeting, input, _, config) = makeTargeting([AttackRule(hotkey: "1")])
    let choosing = targeting.step(reading: onlyTheBattleList([entry(0), entry(1)]), tibiaFocused: false, config: config)
    let attacking = targeting.step(reading: fight([entry(0, hp: 50, alvo: true)], alvoSqm: acrossTheWall, mana: 100), tibiaFocused: false, config: config)
    #expect(input.events.isEmpty)
    #expect(choosing.message == "Tibia fora de foco" && attacking.message == "Tibia fora de foco")
    // The Cavebot doesn't walk over a fight while the player looks at another app.
    #expect(choosing.busy && attacking.busy)
    #expect(attacking.actions.isEmpty)
    #expect(attacking.alvo == entry(0, hp: 50, alvo: true) && attacking.alvoSqm == acrossTheWall)
    let empty = targeting.step(reading: onlyTheBattleList([]), tibiaFocused: false, config: config)
    #expect(!empty.busy)
}

@Test func theLastHPSeenOfTheAlvoIsKeptAfterItLeavesTheBattleList() {
    var (targeting, _, _, config) = makeTargeting()
    #expect(targeting.lastAlvoHp == nil)
    _ = targeting.step(reading: fight([entry(0, hp: 30, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    _ = targeting.step(reading: fight([entry(0, hp: 4, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    _ = targeting.step(reading: fight([entry(0)], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(targeting.lastAlvoHp == 0.04)
}

@Test func emptyBattleListIsNotBusy() {
    var (targeting, input, _, config) = makeTargeting([AttackRule(hotkey: "1")])
    let status = targeting.step(reading: onlyTheBattleList([]), tibiaFocused: true, config: config)
    #expect(input.events.isEmpty)
    #expect(status.message == "Sem Criaturas")
    #expect(!status.busy)
}

@Test func aClickIsGivenTimeToMarkTheAlvoBeforeClickingAgain() {
    var (targeting, input, clock, config) = makeTargeting()
    let unmarked = onlyTheBattleList([entry(0), entry(1)])
    _ = targeting.step(reading: unmarked, tibiaFocused: true, config: config)
    clock.advance(0.2)
    // A second click on the Alvo would stop the attack in Tibia.
    _ = targeting.step(reading: unmarked, tibiaFocused: true, config: config)
    #expect(input.clicks == ["click 0"])
    clock.advance(1)
    _ = targeting.step(reading: unmarked, tibiaFocused: true, config: config)
    #expect(input.clicks == ["click 0", "click 0"])
}

@Test func itDoesNotSwitchTheAlvoInTheMiddleOfAFight() {
    var (targeting, input, _, config) = makeTargeting()
    // The Alvo is the second entry: a new Criatura showed up on top, or the list was re-sorted.
    let status = targeting.step(reading: onlyTheBattleList([entry(0), entry(1, hp: 60, alvo: true)]), tibiaFocused: true, config: config)
    #expect(input.events.isEmpty)
    #expect(status.message == "Atacando")
    #expect(status.alvo == entry(1, hp: 60, alvo: true))
    #expect(status.busy)
}

/// 40×40 sqm of open floor with a wall from top to bottom at x = 32020: from `here`, a
/// Criatura 3 sqm to the east is reachable and one 6 sqm to the east is not.
private let walledFloor: FloorMap = {
    let size = 40
    var costs = [UInt8](repeating: 100, count: size * size)
    for y in 0..<size { costs[y * size + 20] = 255 }
    return FloorMap(z: 7, originX: 32000, originY: 32000, width: size, height: size, colors: [UInt8](repeating: 0, count: size * size), costs: costs, palette: Palette())
}()
private let here = Position(x: 32015, y: 32020, z: 7)
private let reachable = SqmOffset(dx: 3, dy: 0), acrossTheWall = SqmOffset(dx: 6, dy: 0)

/// A reading with the Alvo marked on screen at `alvoSqm` (when given) and the character located.
private func fight(_ entries: [BattleListEntry], alvoSqm: SqmOffset?, creatures: [SqmOffset]? = nil, mana: Double? = nil, harmony: Int? = nil, position: Position? = here) -> TargetingReading {
    let onScreen = creatures ?? alvoSqm.map { [$0] } ?? []
    return TargetingReading(readout: TargetingReadout(battleList: battleList(entries), harmony: harmony.map { HarmonyReading(harmony: $0, area: .zero) }, creatures: CreatureReading(creatures: onScreen, alvo: alvoSqm)), mana: mana.map { $0 / 100 }, position: position, floor: walledFloor)
}

@Test func anAlvoWithoutAPathIsIgnoredAndTheNextEntryIsAttacked() {
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0), entry(1)], alvoSqm: nil), tibiaFocused: true, config: config)
    clock.advance(1)
    let ignored = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: acrossTheWall), tibiaFocused: true, config: config)
    #expect(ignored.actions == [.ignored(sqm: acrossTheWall, reason: .noPath), .attacked(row: 1)])
    #expect(ignored.busy)
    clock.advance(1)
    let next = targeting.step(reading: fight([entry(0), entry(1, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    #expect(next.message == "Atacando" && next.actions.isEmpty)
    #expect(input.clicks == ["click 0", "click 1"])
}

@Test func withoutThePositionTheAStarCheckIsSkipped() {
    var (targeting, input, _, config) = makeTargeting()
    let status = targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: acrossTheWall, position: nil), tibiaFocused: true, config: config)
    #expect(status.message == "Atacando" && status.actions.isEmpty)
    #expect(input.events.isEmpty)
}

@Test func whenEveryCriaturaIsIgnoredItStopsAttackingAndIsNotBusy() {
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: acrossTheWall), tibiaFocused: true, config: config)
    #expect(input.keys == ["esc"])
    clock.advance(1)
    // The ignored Criatura is still in the Battle List, unmarked: it isn't clicked again.
    let status = targeting.step(reading: fight([entry(0)], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(status.message == "Todas as Criaturas ignoradas")
    #expect(!status.busy)
    #expect(input.clicks.isEmpty)
}

@Test func anAlvoThatDoesNotLoseHPIsIgnoredAfterTheTimeWithoutDamage() {
    var (targeting, _, clock, config) = makeTargeting()
    let still = fight([entry(0, hp: 100, alvo: true), entry(1)], alvoSqm: reachable)
    _ = targeting.step(reading: still, tibiaFocused: true, config: config)
    clock.advance(9.9)
    #expect(targeting.step(reading: still, tibiaFocused: true, config: config).actions.isEmpty)
    clock.advance(0.1)
    let status = targeting.step(reading: still, tibiaFocused: true, config: config)
    #expect(status.actions == [.ignored(sqm: reachable, reason: .noDamage), .attacked(row: 1)])
}

@Test func losingHPRestartsTheTimeWithoutDamage() {
    var (targeting, _, clock, config) = makeTargeting()
    config.noDamageTimeout = 7
    _ = targeting.step(reading: fight([entry(0, hp: 100, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(5)
    _ = targeting.step(reading: fight([entry(0, hp: 90, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(6.9)
    #expect(targeting.step(reading: fight([entry(0, hp: 90, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config).actions.isEmpty)
    clock.advance(0.1)
    let status = targeting.step(reading: fight([entry(0, hp: 90, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    #expect(status.actions == [.ignored(sqm: reachable, reason: .noDamage), .stoppedAttack])
}

/// Ignores the Alvo on `sqm` by letting the time without damage run out (Battle List with only it).
private func ignoreAlvo(at sqm: SqmOffset, position: Position?, _ targeting: inout TargetingDecision, _ clock: FakeClock, _ config: TargetingConfig) {
    let still = fight([entry(0, alvo: true)], alvoSqm: sqm, position: position)
    _ = targeting.step(reading: still, tibiaFocused: true, config: config)
    clock.advance(config.noDamageTimeout)
    let status = targeting.step(reading: still, tibiaFocused: true, config: config)
    #expect(status.actions.first == .ignored(sqm: sqm, reason: .noDamage))
    clock.advance(1)
}

@Test func aCriaturaIgnoradaIsRememberedByItsSqmAndConsideredAgainAfterTheTimeIgnored() {
    var (targeting, input, clock, config) = makeTargeting()
    ignoreAlvo(at: reachable, position: here, &targeting, clock, config)
    // Another Criatura shows up below it: the ignored one is tried again (its row can't be
    // trusted), but once marked a sqm away from where it was ignored, the next one is attacked.
    _ = targeting.step(reading: fight([entry(0), entry(1)], alvoSqm: nil), tibiaFocused: true, config: config)
    clock.advance(1)
    let moved = SqmOffset(dx: reachable.dx + 1, dy: reachable.dy - 1)
    let status = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: moved), tibiaFocused: true, config: config)
    #expect(status.actions == [.attacked(row: 1)])
    #expect(input.clicks == ["click 0", "click 1"])
    // Once the time ignored is up, it's attacked like any other Criatura.
    clock.advance(config.ignoredDuration)
    #expect(targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: moved), tibiaFocused: true, config: config).message == "Atacando")
}

@Test func theCharacterWalkingAwayDoesNotMoveTheIgnoredSqm() {
    var (targeting, _, clock, config) = makeTargeting()
    ignoreAlvo(at: reachable, position: here, &targeting, clock, config)
    // Two sqm to the east, the same Criatura is one sqm away on screen: same map sqm.
    let walked = here.offset(dx: 2, dy: 0)
    _ = targeting.step(reading: fight([entry(0), entry(1)], alvoSqm: nil, position: walked), tibiaFocused: true, config: config)
    clock.advance(1)
    let status = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: SqmOffset(dx: 1, dy: 0), position: walked), tibiaFocused: true, config: config)
    #expect(status.actions == [.attacked(row: 1)])
}

// MARK: Regras de ataque

/// The Alvo east of the character, with `around` more Criaturas next to the character.
private func alvoWith(around: [SqmOffset] = [], others: [SqmOffset] = [], mana: Double? = 100, harmony: Int? = nil) -> TargetingReading {
    let alvoSqm = SqmOffset(dx: 1, dy: 0)
    return fight([entry(0, hp: 80, alvo: true)], alvoSqm: alvoSqm, creatures: [alvoSqm] + around + others, mana: mana, harmony: harmony)
}

private let north = SqmOffset(dx: 0, dy: -1), south = SqmOffset(dx: 0, dy: 1), west = SqmOffset(dx: -1, dy: 0)

@Test func theFirstMatchingAttackRuleWins() {
    let rules = [
        AttackRule(hotkey: "4", area: .aoRedor, minCreatures: 3),
        AttackRule(hotkey: "1", area: .alvo),
        AttackRule(hotkey: "2", area: .alvo),
    ]
    var (one, oneInput, _, config) = makeTargeting(rules)
    let single = one.step(reading: alvoWith(), tibiaFocused: true, config: config)
    #expect(oneInput.keys == ["1"])
    #expect(single.actions == [.cast(rules[1], creatures: 1)])

    var (three, threeInput, _, _) = makeTargeting(rules)
    let crowd = three.step(reading: alvoWith(around: [north, south]), tibiaFocused: true, config: config)
    #expect(threeInput.keys == ["4"])
    #expect(crowd.actions == [.cast(rules[0], creatures: 3)])
}

@Test func aoRedorCountsOnlyTheEightNeighbouringSqm() {
    let rule = AttackRule(hotkey: "4", area: .aoRedor, minCreatures: 3)
    var (targeting, input, _, config) = makeTargeting([rule])
    // Two sqm away doesn't count; a diagonal neighbour does.
    _ = targeting.step(reading: alvoWith(around: [north], others: [SqmOffset(dx: 2, dy: 0), SqmOffset(dx: 0, dy: -2)]), tibiaFocused: true, config: config)
    #expect(input.keys.isEmpty)
    _ = targeting.step(reading: alvoWith(around: [north, SqmOffset(dx: -1, dy: 1)]), tibiaFocused: true, config: config)
    #expect(input.keys == ["4"])
}

@Test func noAttackRuleFiresWithoutAnAlvo() {
    var (targeting, input, _, config) = makeTargeting([AttackRule(hotkey: "1"), AttackRule(hotkey: "4", area: .aoRedor)])
    _ = targeting.step(reading: fight([entry(0)], alvoSqm: nil, creatures: [north, south]), tibiaFocused: true, config: config)
    #expect(input.keys.isEmpty)
}

@Test func manaAndHarmoniaMinimumsKeepARuleFromFiring() {
    let spender = AttackRule(hotkey: "5", minHarmony: 5)
    let strong = AttackRule(hotkey: "3", minMana: 30)
    let basic = AttackRule(hotkey: "1")
    var (targeting, input, clock, config) = makeTargeting([spender, strong, basic])
    config.attackCooldown = 0
    config.noDamageTimeout = 1_000
    let steps: [(mana: Double?, harmony: Int?)] = [(20, 4), (30, 4), (30, 5), (nil, nil), (100, nil)]
    for step in steps {
        _ = targeting.step(reading: alvoWith(mana: step.mana, harmony: step.harmony), tibiaFocused: true, config: config)
        clock.advance(10)
    }
    // Without a reading of Mana or Harmonia, a rule that needs it doesn't fire.
    #expect(input.keys == ["1", "3", "5", "1", "3"])
}

@Test func disabledRulesAndRulesWithAnInvalidHotkeyDoNotFire() {
    var (targeting, input, _, config) = makeTargeting([
        AttackRule(enabled: false, hotkey: "4"),
        AttackRule(hotkey: "F13"),
        AttackRule(hotkey: "1"),
    ])
    _ = targeting.step(reading: alvoWith(), tibiaFocused: true, config: config)
    #expect(input.keys == ["1"])
}

@Test func theCanalAtaqueAndEachSpellWaitForTheirCooldowns() {
    let strong = AttackRule(hotkey: "3", cooldown: 4)
    let basic = AttackRule(hotkey: "1", cooldown: 2)
    var (targeting, input, clock, config) = makeTargeting([strong, basic])
    config.attackCooldown = 2
    func at(_ t: TimeInterval) {
        clock.now = Date(timeIntervalSince1970: 1_000 + t)
        _ = targeting.step(reading: alvoWith(), tibiaFocused: true, config: config)
    }
    at(0)    // 3
    at(1.9)  // Canal ataque busy
    at(2)    // 3 is cooling down: 1
    at(3.9)  // Canal ataque busy
    at(4)    // 3 again
    #expect(input.keys == ["3", "1", "3"])
}

// MARK: Virada

@Test func beforeADirectionalRuleItTurnsToTheBiggestConeAndCastsInTheNextStep() {
    let wave = AttackRule(hotkey: "5", area: .direcional, minCreatures: 3)
    var (targeting, input, clock, config) = makeTargeting([wave])
    // North cone: up to 3 sqm, where |dy| ≥ |dx|. The Alvo is alone to the east.
    let reading = alvoWith(others: [SqmOffset(dx: 0, dy: -1), SqmOffset(dx: 1, dy: -2), SqmOffset(dx: -1, dy: -3), SqmOffset(dx: 0, dy: -4)])
    let turned = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(turned.actions == [.turned(.north, creatures: 3)])
    #expect(input.keys == ["shift+w"])
    clock.advance(0.2)
    let cast = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(cast.actions == [.cast(wave, creatures: 3)])
    #expect(input.keys == ["shift+w", "5"])
}

@Test func aTieBetweenConesTurnsToTheAlvosSide() {
    let wave = AttackRule(hotkey: "5", area: .direcional, minCreatures: 2)
    var (targeting, input, _, config) = makeTargeting([wave])
    let alvoSqm = SqmOffset(dx: 0, dy: 1)
    let reading = fight([entry(0, alvo: true)], alvoSqm: alvoSqm, creatures: [alvoSqm, SqmOffset(dx: 1, dy: 2), north, SqmOffset(dx: 0, dy: -2)])
    _ = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(input.keys == ["shift+s"])
}

@Test func aDiagonalCriaturaCountsForBothSides() {
    #expect(TargetingDecision.cone(.north, creatures: [SqmOffset(dx: 1, dy: -1)]) == 1)
    #expect(TargetingDecision.cone(.east, creatures: [SqmOffset(dx: 1, dy: -1)]) == 1)
    #expect(TargetingDecision.cone(.south, creatures: [SqmOffset(dx: 1, dy: -1)]) == 0)
}

@Test func itOnlyTurnsBeforeADirectionalRule() {
    var (targeting, input, clock, config) = makeTargeting([
        AttackRule(hotkey: "5", area: .direcional, minCreatures: 4),
        AttackRule(hotkey: "1"),
    ])
    config.turnKeys.north = "up"
    let reading = alvoWith(others: [north, SqmOffset(dx: 0, dy: -2)])
    _ = targeting.step(reading: reading, tibiaFocused: true, config: config)
    // The wave needs 4: the single-target spell fires without turning.
    #expect(input.keys == ["1"])
    clock.advance(3)
    config.rules[0].minCreatures = 2
    _ = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(input.keys == ["1", "up"])
}

@Test func withoutAnyTurnTheDirectionalRuleTurnsAgain() {
    let wave = AttackRule(hotkey: "5", area: .direcional, minCreatures: 2)
    var (targeting, input, clock, config) = makeTargeting([wave])
    let northCrowd = alvoWith(others: [north, SqmOffset(dx: 0, dy: -2)])
    _ = targeting.step(reading: northCrowd, tibiaFocused: true, config: config)
    clock.advance(0.2)
    // The Criaturas walked south of the character before the spell went out.
    let southCrowd = alvoWith(others: [south, SqmOffset(dx: 0, dy: 2)])
    _ = targeting.step(reading: southCrowd, tibiaFocused: true, config: config)
    #expect(input.keys == ["shift+w", "shift+s"])
}

@Test func withoutThePositionTheIgnoredSqmIsRememberedOnScreen() {
    var (targeting, _, clock, config) = makeTargeting()
    ignoreAlvo(at: reachable, position: nil, &targeting, clock, config)
    _ = targeting.step(reading: fight([entry(0), entry(1)], alvoSqm: nil, position: nil), tibiaFocused: true, config: config)
    clock.advance(1)
    let same = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: reachable, position: nil), tibiaFocused: true, config: config)
    #expect(same.actions == [.attacked(row: 1)])
    clock.advance(1)
    // Two sqm away on screen is another Criatura.
    let other = targeting.step(reading: fight([entry(0), entry(1, alvo: true)], alvoSqm: SqmOffset(dx: -2, dy: 0), position: nil), tibiaFocused: true, config: config)
    #expect(other.message == "Atacando" && other.actions.isEmpty)
}

// MARK: Loot

@Test func whenTheAlvoDiesQuickLootIsPressedOnce() {
    var (targeting, input, clock, config) = makeTargeting()
    config.quickLootHotkey = "shift+r"
    _ = targeting.step(reading: fight([entry(0, hp: 30, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    _ = targeting.step(reading: fight([entry(0, hp: 5, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(0.2)
    let died = targeting.step(reading: fight([], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(input.keys == ["shift+r"])
    #expect(died.actions == [.quickLoot(corpse: nil)])
    clock.advance(0.2)
    _ = targeting.step(reading: fight([], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(input.keys == ["shift+r"])
}

@Test func whenTheAlvoLeavesTheScreenWithHighHPNothingIsPressed() {
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, hp: 90, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(0.2)
    let left = targeting.step(reading: fight([], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(input.events.isEmpty)
    #expect(left.actions.isEmpty)
}

/// The Área do jogo in window pixels: 15×11 sqm of 100 px, the character's sqm spanning
/// x 800…900 and y 550…650.
private let gameArea = CGRect(x: 100, y: 50, width: 1500, height: 1100)

/// After the fight: the Battle List as given (empty by default) and the Corpos com loot on screen.
private func corpses(_ sqm: [SqmOffset], entries: [BattleListEntry] = [], position: Position? = here) -> TargetingReading {
    TargetingReading(readout: TargetingReadout(battleList: battleList(entries), gameArea: gameArea, creatures: CreatureReading(creatures: [], alvo: nil), corpses: sqm), position: position, floor: walledFloor)
}

@Test func anAdjacentCorpseOnlyGetsQuickLoot() {
    var (targeting, input, _, config) = makeTargeting()
    let corpse = SqmOffset(dx: -1, dy: 1)
    let status = targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config)
    #expect(input.events == ["key r"])
    #expect(status.actions == [.quickLoot(corpse: corpse)])
    #expect(status.message == "Pegando loot")
    #expect(status.busy)
}

@Test func aFarCorpseIsClickedToWalkThereAndLootedOnArrival() {
    var (targeting, input, clock, config) = makeTargeting()
    let far = SqmOffset(dx: 3, dy: 0)
    let walk = targeting.step(reading: corpses([far]), tibiaFocused: true, config: config)
    // The center of the sqm 3 to the east of the character's (850, 600).
    #expect(input.events == ["click (1150, 600)"])
    #expect(walk.actions == [.walkedToCorpse(far)])
    #expect(walk.busy)
    clock.advance(0.4)
    // Two sqm walked: the corpse is next to the character.
    let arrived = targeting.step(reading: corpses([SqmOffset(dx: 1, dy: 0)], position: here.offset(dx: 2, dy: 0)), tibiaFocused: true, config: config)
    #expect(input.events == ["click (1150, 600)", "key r"])
    #expect(arrived.actions == [.quickLoot(corpse: SqmOffset(dx: 1, dy: 0))])
}

@Test func aCorpseOutOfTheRadiusIsIgnored() {
    var (targeting, input, _, config) = makeTargeting()
    config.corpseRadius = 3
    let status = targeting.step(reading: corpses([SqmOffset(dx: -4, dy: 2), SqmOffset(dx: 1, dy: 5)]), tibiaFocused: true, config: config)
    #expect(input.events.isEmpty)
    #expect(status.message == "Sem Criaturas")
    #expect(!status.busy)
}

@Test func aCorpseWhoseRingDoesNotGoAwayIsGivenUpAfterTheAttempts() {
    var (targeting, input, clock, config) = makeTargeting()
    config.corpseAttempts = 2
    let stuck = SqmOffset(dx: 0, dy: 1), next = SqmOffset(dx: 0, dy: -3)
    let reading = corpses([stuck, next])
    _ = targeting.step(reading: reading, tibiaFocused: true, config: config)
    clock.advance(0.2)
    // The ring takes a moment to go away: no second press right away.
    let waiting = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(waiting.busy && waiting.actions.isEmpty)
    clock.advance(0.8)
    _ = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(input.events == ["key r", "key r"])
    clock.advance(1)
    let gaveUp = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(gaveUp.actions == [.gaveUpCorpse(stuck), .walkedToCorpse(next)])
    clock.advance(1)
    // Only the given-up corpse is left: nothing to do.
    let done = targeting.step(reading: corpses([stuck]), tibiaFocused: true, config: config)
    #expect(done.actions.isEmpty && !done.busy)
    #expect(input.keys == ["r", "r"])
}

@Test func aCorpseTheCharacterCannotReachIsGivenUpAfterTheAttempts() {
    var (targeting, input, clock, config) = makeTargeting()
    config.corpseAttempts = 2
    let blocked = corpses([SqmOffset(dx: 3, dy: 0)])
    _ = targeting.step(reading: blocked, tibiaFocused: true, config: config)
    clock.advance(0.2)
    // Still walking: no second click right away.
    let walking = targeting.step(reading: blocked, tibiaFocused: true, config: config)
    #expect(walking.busy && walking.actions.isEmpty)
    clock.advance(0.8)
    _ = targeting.step(reading: blocked, tibiaFocused: true, config: config)
    #expect(input.clicks == ["click (1150, 600)", "click (1150, 600)"])
    clock.advance(1)
    let gaveUp = targeting.step(reading: blocked, tibiaFocused: true, config: config)
    #expect(gaveUp.actions == [.gaveUpCorpse(SqmOffset(dx: 3, dy: 0))])
    #expect(!gaveUp.busy)
    #expect(input.clicks.count == 2)
}

@Test func itIsBusyWhileACorpseIsPendingAndFreeOnceItsRingIsGone() {
    var (targeting, input, clock, config) = makeTargeting()
    let corpse = SqmOffset(dx: 2, dy: -2)
    // The Cavebot doesn't walk away from a corpse while the player looks at another app.
    let away = targeting.step(reading: corpses([corpse]), tibiaFocused: false, config: config)
    #expect(away.busy && away.message == "Tibia fora de foco")
    #expect(input.events.isEmpty)
    #expect(targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config).busy)
    clock.advance(0.2)
    let looted = targeting.step(reading: corpses([]), tibiaFocused: true, config: config)
    #expect(!looted.busy && looted.message == "Sem Criaturas")
    #expect(!targeting.step(reading: corpses([]), tibiaFocused: false, config: config).busy)
}

@Test func aNewDeathForgetsTheCorpsesGivenUpOn() {
    var (targeting, input, clock, config) = makeTargeting()
    config.corpseAttempts = 1
    let corpse = SqmOffset(dx: 1, dy: 1)
    _ = targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config)
    clock.advance(1)
    #expect(targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config).actions == [.gaveUpCorpse(corpse)])
    // Another Criatura dies on the same sqm: a new corpse.
    _ = targeting.step(reading: fight([entry(0, hp: 10, alvo: true)], alvoSqm: corpse), tibiaFocused: true, config: config)
    clock.advance(0.2)
    _ = targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config)
    clock.advance(1)
    let again = targeting.step(reading: corpses([corpse]), tibiaFocused: true, config: config)
    #expect(again.actions == [.quickLoot(corpse: corpse)])
    #expect(input.keys == ["r", "r", "r"])
}

@Test func corpsesWaitWhileThereIsACriaturaToAttack() {
    var (targeting, input, _, config) = makeTargeting()
    let status = targeting.step(reading: corpses([SqmOffset(dx: 1, dy: 0)], entries: [entry(0)]), tibiaFocused: true, config: config)
    #expect(input.events == ["click 0"])
    #expect(status.message == "Escolhendo Alvo")
}

@Test func corpsesAreLootedWhenTheMarkedAlvoIsIgnoredAndNoOtherCriaturaIsLeft() {
    var (targeting, input, clock, config) = makeTargeting()
    let corpse = SqmOffset(dx: -1, dy: 0)
    // The Alvo behind the wall is still marked, and a corpse lies next to the character.
    var reading = fight([entry(0, alvo: true)], alvoSqm: acrossTheWall)
    reading.readout.corpses = [corpse]
    reading.readout.gameArea = gameArea
    let ignored = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(ignored.actions == [.ignored(sqm: acrossTheWall, reason: .noPath), .stoppedAttack, .quickLoot(corpse: corpse)])
    #expect(ignored.busy && ignored.message == "Pegando loot")
    clock.advance(0.2)
    // Still marked while Tibia handles the stop key: the corpse keeps it busy.
    let waiting = targeting.step(reading: reading, tibiaFocused: true, config: config)
    #expect(waiting.busy)
    #expect(input.keys == ["esc", "r"])
}

@Test func anAlvoUnmarkedWhileStillInTheBattleListDidNotDie() {
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, hp: 30, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    _ = targeting.step(reading: fight([entry(0, hp: 5, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(0.2)
    // Esc, or Tibia lost the alvo: the entry is still listed with its low HP.
    let unmarked = targeting.step(reading: fight([entry(0, hp: 5), entry(1)], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(!input.keys.contains("r"))
    #expect(unmarked.actions == [.attacked(row: 0)])
}

@Test func anAlvoThatLeavesTheBattleListWithLowHPDiedEvenWithOtherCriaturasLeft() {
    var (targeting, input, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, hp: 5, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(0.2)
    let died = targeting.step(reading: fight([entry(0)], alvoSqm: nil), tibiaFocused: true, config: config)
    #expect(died.actions == [.quickLoot(corpse: nil), .attacked(row: 0)])
    #expect(input.keys == ["r"])
}

@Test func anotherAlvoMarkedFarAwayStartsANewFightAndGetsItsOwnPathCheck() {
    var (targeting, _, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(5)
    // The player clicked the other Criatura, across the wall: no step without a marked Alvo.
    let switched = targeting.step(reading: fight([entry(0), entry(1, alvo: true)], alvoSqm: acrossTheWall), tibiaFocused: true, config: config)
    #expect(switched.actions.first == .ignored(sqm: acrossTheWall, reason: .noPath))
}

@Test func anotherAlvoMarkedWithMoreHPGetsItsOwnTimeWithoutDamage() {
    var (targeting, _, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, hp: 30, alvo: true), entry(1)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(9)
    // Next to it, a Criatura with full HP is the Alvo now: it can't have healed that much.
    let neighbour = SqmOffset(dx: reachable.dx, dy: reachable.dy + 1)
    _ = targeting.step(reading: fight([entry(0, hp: 30), entry(1, alvo: true)], alvoSqm: neighbour), tibiaFocused: true, config: config)
    clock.advance(9)
    let status = targeting.step(reading: fight([entry(0, hp: 30), entry(1, alvo: true)], alvoSqm: neighbour), tibiaFocused: true, config: config)
    #expect(status.message == "Atacando" && status.actions.isEmpty)
}

@Test func thePathfinderTellsNoPathFromAnUnknownMap() {
    #expect(Pathfinder.search(on: walledFloor, from: here, to: here.offset(dx: 3, dy: 0)) == .found([here, here.offset(dx: 1, dy: 0), here.offset(dx: 2, dy: 0), here.offset(dx: 3, dy: 0)]))
    #expect(Pathfinder.search(on: walledFloor, from: here, to: here.offset(dx: 6, dy: 0)) == .noPath)
    // Past the edge of the map data: nothing can be said.
    #expect(Pathfinder.search(on: walledFloor, from: here, to: Position(x: 32050, y: 32020, z: 7)) == .unknown)
    #expect(Pathfinder.findPath(on: walledFloor, from: here, to: Position(x: 32050, y: 32020, z: 7)) == nil)
}

@Test func anAlvoOutsideTheMapDataIsNotIgnoredForWantOfAPath() {
    var (targeting, _, _, config) = makeTargeting()
    // Near the east edge of the floor: the Alvo's sqm is past the map data.
    let nearTheEdge = Position(x: 32036, y: 32020, z: 7)
    let status = targeting.step(reading: fight([entry(0, alvo: true), entry(1)], alvoSqm: SqmOffset(dx: 5, dy: 0), position: nearTheEdge), tibiaFocused: true, config: config)
    #expect(status.message == "Atacando" && status.actions.isEmpty)
}

@Test func anAlvoIgnoredWithoutItsSqmStaysIgnoredWhileTheBattleListChanges() {
    var (targeting, input, clock, config) = makeTargeting()
    func step(_ entries: [BattleListEntry]) -> TargetingStatus {
        // The Alvo's red square isn't read: no sqm at all.
        targeting.step(reading: fight(entries, alvoSqm: nil), tibiaFocused: true, config: config)
    }
    _ = step([entry(0, alvo: true)])
    clock.advance(config.noDamageTimeout)
    #expect(step([entry(0, alvo: true)]).actions == [.ignored(sqm: nil, reason: .noDamage), .stoppedAttack])
    clock.advance(1)
    // Another Criatura shows up below it: that one is attacked, not the ignored one.
    #expect(step([entry(0), entry(1)]).actions == [.attacked(row: 1)])
    clock.advance(1)
    _ = step([entry(0), entry(1, hp: 60, alvo: true)])
    _ = step([entry(0), entry(1, hp: 3, alvo: true), entry(2)])
    clock.advance(0.2)
    // It died and the list changed size twice: the ignored one is still left alone.
    #expect(step([entry(0), entry(1)]).actions == [.quickLoot(corpse: nil), .attacked(row: 1)])
    #expect(input.clicks == ["click 1", "click 1"])
    // Once the time ignored is up, it's attacked like any other Criatura.
    clock.advance(config.ignoredDuration)
    #expect(step([entry(0)]).actions == [.attacked(row: 0)])
}

@Test func theSameAlvoWalkingAroundKeepsItsFight() {
    var (targeting, _, clock, config) = makeTargeting()
    _ = targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: reachable), tibiaFocused: true, config: config)
    clock.advance(5)
    _ = targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: SqmOffset(dx: 2, dy: 1)), tibiaFocused: true, config: config)
    clock.advance(5)
    let status = targeting.step(reading: fight([entry(0, alvo: true)], alvoSqm: SqmOffset(dx: 1, dy: 1)), tibiaFocused: true, config: config)
    #expect(status.actions.first == .ignored(sqm: SqmOffset(dx: 1, dy: 1), reason: .noDamage))
}
