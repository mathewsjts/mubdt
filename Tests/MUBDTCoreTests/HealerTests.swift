import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Records the hotkeys the Healer presses instead of sending them to the system.
private final class FakeKeyboard {
    var pressed: [String] = []

    func press(_ hotkey: String) -> Bool {
        pressed.append(hotkey)
        return true
    }
}

private final class FakeClock {
    var now = Date(timeIntervalSince1970: 1_000)

    func advance(_ seconds: TimeInterval) { now += seconds }
}

private let anyAreas = VitalsAreas(hp: CGRect(x: 0, y: 0, width: 100, height: 10), mana: CGRect(x: 110, y: 0, width: 100, height: 10))

/// A reading with HP and Mana in percent.
private func reading(hp: Double, mana: Double) -> VitalsReading {
    VitalsReading(hp: hp / 100, mana: mana / 100, areas: anyAreas)
}

private func rule(_ resource: VitalsBar, below: Double, minMana: Double? = nil, hotkey: String, _ channel: HealChannel, enabled: Bool = true) -> CureRule {
    CureRule(enabled: enabled, resource: resource, below: below, minMana: minMana, hotkey: hotkey, channel: channel)
}

/// A decision step with a fake keyboard and clock, and the rules in priority order.
private func makeHealer(_ rules: [CureRule]) -> (HealerDecision, FakeKeyboard, FakeClock, HealerConfig) {
    let keyboard = FakeKeyboard(), clock = FakeClock()
    var config = HealerConfig()
    config.rules = rules
    return (HealerDecision(keyboard: keyboard.press, clock: { clock.now }), keyboard, clock, config)
}

@Test func firstMatchingRuleOfAChannelWins() {
    var (healer, keyboard, _, config) = makeHealer([
        rule(.hp, below: 30, hotkey: "1", .spell),
        rule(.hp, below: 70, hotkey: "2", .spell),
        rule(.hp, below: 90, hotkey: "3", .spell),
    ])
    let status = healer.step(reading: reading(hp: 50, mana: 100), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["2"])
    #expect(status.fired.map(\.hotkey) == ["2"])
    #expect(status.hp == 0.5)
    #expect(status.mana == 1)
}

@Test func spellAndPotionFireInTheSameStep() {
    var (healer, keyboard, _, config) = makeHealer([
        rule(.hp, below: 40, hotkey: "-", .potion),
        rule(.hp, below: 70, hotkey: "2", .spell),
    ])
    let status = healer.step(reading: reading(hp: 30, mana: 100), tibiaFocused: true, config: config)
    #expect(Set(keyboard.pressed) == ["-", "2"])
    #expect(status.fired.count == 2)
}

@Test func channelWaitsForItsCooldown() {
    var (healer, keyboard, clock, config) = makeHealer([
        rule(.hp, below: 70, hotkey: "2", .spell),
        rule(.hp, below: 70, hotkey: "-", .potion),
    ])
    config.spellCooldown = 1
    config.potionCooldown = 2
    let low = reading(hp: 50, mana: 100)
    _ = healer.step(reading: low, tibiaFocused: true, config: config)
    clock.advance(0.5)
    #expect(healer.step(reading: low, tibiaFocused: true, config: config).fired.isEmpty)
    clock.advance(0.5)
    #expect(healer.step(reading: low, tibiaFocused: true, config: config).fired.map(\.hotkey) == ["2"])
    clock.advance(1)
    #expect(healer.step(reading: low, tibiaFocused: true, config: config).fired.map(\.hotkey).sorted() == ["-", "2"])
    #expect(keyboard.pressed.sorted() == ["-", "-", "2", "2", "2"])
}

@Test func hpPotionBlocksManaPotionInTheSameStep() {
    var (healer, keyboard, clock, config) = makeHealer([
        rule(.hp, below: 40, hotkey: "-", .potion),
        rule(.mana, below: 50, hotkey: "=", .potion),
    ])
    let both = reading(hp: 30, mana: 20)
    _ = healer.step(reading: both, tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["-"])
    // Once HP recovers, the mana potion gets its turn after the shared cooldown.
    clock.advance(1)
    _ = healer.step(reading: reading(hp: 80, mana: 20), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["-", "="])
}

@Test func manaMinimumKeepsARuleFromFiring() {
    var (healer, keyboard, clock, config) = makeHealer([
        rule(.hp, below: 60, minMana: 10, hotkey: "2", .spell),
        rule(.hp, below: 60, hotkey: "3", .spell),
    ])
    _ = healer.step(reading: reading(hp: 50, mana: 5), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["3"])
    clock.advance(1)
    _ = healer.step(reading: reading(hp: 50, mana: 10), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["3", "2"])
}

@Test func disabledRuleIsIgnored() {
    var (healer, keyboard, _, config) = makeHealer([
        rule(.mana, below: 50, hotkey: "=", .potion, enabled: false),
        rule(.hp, below: 90, hotkey: "-", .potion),
    ])
    _ = healer.step(reading: reading(hp: 80, mana: 20), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["-"])
}

@Test func ruleWithInvalidHotkeyDoesNotFire() {
    var (healer, keyboard, _, config) = makeHealer([
        rule(.hp, below: 60, hotkey: "ctrl+", .spell),
        rule(.hp, below: 60, hotkey: "F13", .spell),
        rule(.hp, below: 60, hotkey: "3", .spell),
    ])
    #expect(!config.rules[0].hasValidHotkey && !config.rules[1].hasValidHotkey && config.rules[2].hasValidHotkey)
    let status = healer.step(reading: reading(hp: 50, mana: 100), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["3"])
    #expect(status.fired.map(\.hotkey) == ["3"])
}

private let alwaysMatching = [rule(.hp, below: 101, hotkey: "2", .spell), rule(.mana, below: 101, hotkey: "=", .potion)]

@Test func withoutAReadingNothingIsPressed() {
    var (healer, keyboard, _, config) = makeHealer(alwaysMatching)
    let status = healer.step(reading: nil, tibiaFocused: true, config: config)
    #expect(keyboard.pressed.isEmpty)
    #expect(status.fired.isEmpty)
    #expect(status.message == "barras não encontradas")
    #expect(status.hp == nil && status.mana == nil)
}

@Test func withTibiaOutOfFocusNothingIsPressed() {
    var (healer, keyboard, _, config) = makeHealer(alwaysMatching)
    let status = healer.step(reading: reading(hp: 10, mana: 10), tibiaFocused: false, config: config)
    #expect(keyboard.pressed.isEmpty)
    #expect(status.fired.isEmpty)
    #expect(status.message == "Tibia fora de foco")
    #expect(status.hp == 0.1 && status.mana == 0.1)
}

@Test func oldConfigWithoutHealerOpensWithDefaults() throws {
    let old = #"{"minimapRect":[[10,20],[100,100]],"tickInterval":0.3}"#
    let config = try JSONDecoder().decode(BotConfig.self, from: Data(old.utf8))
    #expect(config.healer.rules.isEmpty)
    #expect(config.healer.spellCooldown == 1 && config.healer.potionCooldown == 1)
    #expect(config.healer.interval == 0.1)
    #expect(config.tickInterval == 0.3)
}

@Test func healerConfigWithMissingFieldsKeepsTheDefaults() throws {
    let partial = #"{"healer":{"potionCooldown":2,"rules":[{"resource":"mana","below":40,"hotkey":"=","channel":"potion"}]}}"#
    let healer = try JSONDecoder().decode(BotConfig.self, from: Data(partial.utf8)).healer
    #expect(healer.potionCooldown == 2 && healer.spellCooldown == 1 && healer.interval == 0.1)
    let rule = try #require(healer.rules.first)
    #expect(rule.enabled && rule.resource == .mana && rule.below == 40 && rule.minMana == nil && rule.hotkey == "=" && rule.channel == .potion)
}

@Test func cureRulesSurviveSaving() throws {
    var config = BotConfig()
    config.healer.rules = [rule(.hp, below: 60, minMana: 10, hotkey: "2", .spell), rule(.mana, below: 30, hotkey: "=", .potion, enabled: false)]
    config.healer.spellCooldown = 1.2
    config.healer.interval = 0.15
    let decoded = try JSONDecoder().decode(BotConfig.self, from: JSONEncoder().encode(config))
    #expect(decoded.healer == config.healer)
}

@Test func draggingARuleUpRaisesItsPriority() {
    var (healer, keyboard, _, config) = makeHealer([
        rule(.hp, below: 30, hotkey: "1", .spell),
        rule(.hp, below: 70, hotkey: "2", .spell),
        rule(.mana, below: 50, hotkey: "=", .potion),
    ])
    // Drags "2" to the top of the list.
    config.moveRules(fromOffsets: [1], toOffset: 0)
    #expect(config.rules.map(\.hotkey) == ["2", "1", "="])
    _ = healer.step(reading: reading(hp: 20, mana: 100), tibiaFocused: true, config: config)
    #expect(keyboard.pressed == ["2"])
}

@Test func draggingARuleToTheEndPutsItLast() {
    var config = HealerConfig()
    config.rules = [rule(.hp, below: 30, hotkey: "1", .spell), rule(.hp, below: 70, hotkey: "2", .spell), rule(.hp, below: 90, hotkey: "3", .spell)]
    // The list gives the drop offset as counted before the move: after "3" is offset 3.
    config.moveRules(fromOffsets: [0], toOffset: 3)
    #expect(config.rules.map(\.hotkey) == ["2", "3", "1"])
    config.moveRules(fromOffsets: [0, 1], toOffset: 3)
    #expect(config.rules.map(\.hotkey) == ["1", "2", "3"])
}

@Test func newOrderAndCooldownsSurviveSaving() throws {
    var config = BotConfig()
    config.healer.rules = [rule(.hp, below: 30, hotkey: "1", .spell), rule(.hp, below: 70, hotkey: "2", .spell)]
    config.healer.moveRules(fromOffsets: [1], toOffset: 0)
    config.healer.spellCooldown = 1.5
    config.healer.potionCooldown = 0.8
    config.healer.interval = 0.2
    let decoded = try JSONDecoder().decode(BotConfig.self, from: JSONEncoder().encode(config)).healer
    #expect(decoded.rules.map(\.hotkey) == ["2", "1"])
    #expect(decoded.spellCooldown == 1.5 && decoded.potionCooldown == 0.8 && decoded.interval == 0.2)
}

@Test func ruleSummaryWritesThresholdsAsTyped() {
    #expect(rule(.hp, below: 60, minMana: 10, hotkey: "2", .spell).summary == "HP abaixo de 60% com Mana ≥ 10% (Cura)")
    #expect(rule(.mana, below: 32.5, hotkey: "=", .potion).summary == "Mana abaixo de 32.5% (Poção)")
}

@Test func healingChannelIsCalledCura() {
    #expect(HealChannel.spell.label == "Cura")
    #expect(HealChannel.potion.label == "Poção")
}

@Test func configSavedBeforeTheCuraRenameOpensWithTheSameRulesAndChannels() throws {
    let saved = #"{"healer":{"spellCooldown":1.5,"potionCooldown":0.8,"rules":[{"resource":"hp","below":60,"minMana":10,"hotkey":"2","channel":"spell"},{"resource":"mana","below":30,"hotkey":"=","channel":"potion"}]}}"#
    let healer = try JSONDecoder().decode(BotConfig.self, from: Data(saved.utf8)).healer
    #expect(healer.rules.map(\.channel) == [.spell, .potion])
    #expect(healer.rules.map(\.hotkey) == ["2", "="])
    #expect(healer.spellCooldown == 1.5 && healer.potionCooldown == 0.8)
    // Saving again keeps the old value, so a config still opens in an older build.
    let encoded = String(decoding: try JSONEncoder().encode(healer), as: UTF8.self)
    #expect(encoded.contains(#""channel":"spell""#))
    #expect(encoded.contains(#""spellCooldown":1.5"#))
}
