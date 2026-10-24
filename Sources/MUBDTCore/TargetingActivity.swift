import Foundation

/// One thing the Targeting did, for "Últimas ações".
public struct TargetingActionRecord: Identifiable, Sendable {
    public let id = UUID()
    public let date: Date
    public let action: TargetingAction
    /// For a Regra de ataque cast: its position in the list when it fired (its priority).
    public let ruleNumber: Int?
}

/// What the Targeting did lately: "Últimas ações" and the Regra de ataque that blinks in the list.
public struct TargetingActivity: Sendable {
    /// Actions kept in "Últimas ações".
    public static let limit = 50

    /// Newest first.
    public private(set) var recent: [TargetingActionRecord] = []
    /// When each Regra de ataque was last cast.
    public private(set) var firedAt: [UUID: Date] = [:]

    public init() {}

    /// Keeps the actions of one step, in the order they happened, numbering the rules cast by
    /// their place in `rules`.
    public mutating func record(_ status: TargetingStatus, rules: [AttackRule], at date: Date) {
        guard !status.actions.isEmpty else { return }
        for action in status.actions {
            var number: Int?
            if case let .cast(rule, _) = action {
                firedAt[rule.id] = date
                number = rules.firstIndex { $0.id == rule.id }.map { $0 + 1 }
            }
            recent.insert(TargetingActionRecord(date: date, action: action, ruleNumber: number), at: 0)
        }
        if recent.count > Self.limit { recent.removeLast(recent.count - Self.limit) }
    }
}
