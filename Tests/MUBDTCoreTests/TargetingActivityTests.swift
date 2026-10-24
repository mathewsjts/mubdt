import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

// "Últimas ações" and the Regra de ataque that blinks in the Targeting tab.

private let t0 = Date(timeIntervalSince1970: 1_000)

@Test func recordsTheActionsOfAStepNewestFirst() {
    var activity = TargetingActivity()
    activity.record(TargetingStatus(state: .attacking, actions: [.quickLoot(corpse: nil), .attacked(row: 1)]), rules: [], at: t0)
    activity.record(TargetingStatus(state: .attacking, actions: [.stoppedAttack]), rules: [], at: t0 + 1)
    #expect(activity.recent.map(\.action) == [.stoppedAttack, .attacked(row: 1), .quickLoot(corpse: nil)])
    #expect(activity.recent.map(\.date) == [t0 + 1, t0, t0])
}

@Test func aCastRuleIsNumberedByItsPlaceInTheListAndMarkedAsFired() {
    let first = AttackRule(hotkey: "1"), second = AttackRule(hotkey: "2", area: .aoRedor, minCreatures: 2)
    var activity = TargetingActivity()
    activity.record(TargetingStatus(state: .attacking, actions: [.cast(second, creatures: 3)]), rules: [first, second], at: t0)
    #expect(activity.recent.first?.ruleNumber == 2)
    #expect(activity.firedAt[second.id] == t0)
    #expect(activity.firedAt[first.id] == nil)
}

@Test func otherActionsHaveNoRuleNumber() {
    var activity = TargetingActivity()
    activity.record(TargetingStatus(state: .attacking, actions: [.turned(.east, creatures: 2)]), rules: [AttackRule()], at: t0)
    #expect(activity.recent.first?.ruleNumber == nil)
    #expect(activity.firedAt.isEmpty)
}

@Test func keepsTheLastFiftyActions() {
    var activity = TargetingActivity()
    for row in 0..<60 {
        activity.record(TargetingStatus(state: .choosing, actions: [.attacked(row: row)]), rules: [], at: t0 + Double(row))
    }
    #expect(activity.recent.count == 50)
    #expect(activity.recent.first?.action == .attacked(row: 59))
    #expect(activity.recent.last?.action == .attacked(row: 10))
}
