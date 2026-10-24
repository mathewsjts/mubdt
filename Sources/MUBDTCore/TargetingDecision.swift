import CoreGraphics
import Foundation

/// Everything the Targeting read in one frame. Only the Battle List is required; the rest makes
/// the decision better when it's there.
public struct TargetingReading {
    /// Who exists, in which order, and which entry is the Alvo; nil when the window wasn't found.
    public var battleList: BattleListReading?
    /// Criaturas and the Alvo's sqm in the Área do jogo; nil without the Área do jogo.
    public var creatures: CreatureReading?
    /// Corpos com loot in the Área do jogo, nearest first (used after the fight, ticket 07).
    public var corpses: [SqmOffset]
    /// Harmonia, 0…5; nil when the row wasn't found.
    public var harmony: Int?
    /// Mana as a fraction from 0 to 1 (`VitalsReader`); nil when the bars weren't read.
    public var mana: Double?
    /// The character on the map; nil when the minimap wasn't located.
    public var position: Position?
    /// The floor the character is on, for the A* check; nil when it isn't loaded.
    public var floor: FloorMap?

    public init(battleList: BattleListReading?, creatures: CreatureReading? = nil, corpses: [SqmOffset] = [], harmony: Int? = nil, mana: Double? = nil, position: Position? = nil, floor: FloorMap? = nil) {
        self.battleList = battleList
        self.creatures = creatures
        self.corpses = corpses
        self.harmony = harmony
        self.mana = mana
        self.position = position
        self.floor = floor
    }
}

/// Why a Criatura became a Criatura ignorada.
public enum IgnoreReason: Equatable, Sendable {
    /// The Pathfinder found no way from the character to it.
    case noPath
    /// It was the Alvo and didn't lose HP for `noDamageTimeout` seconds.
    case noDamage

    public var label: String {
        switch self {
        case .noPath: "sem caminho no mapa"
        case .noDamage: "sem perder HP"
        }
    }
}

/// One thing the Targeting did in a step, for the Log.
public enum TargetingAction: Equatable, Sendable {
    /// Clicked the Battle List entry at `row` (0 is the top) to make it the Alvo.
    case attacked(row: Int)
    /// The Alvo became a Criatura ignorada; `sqm` is where it was on screen, when known.
    case ignored(sqm: SqmOffset?, reason: IgnoreReason)
    /// Pressed the stop-attack key: the Alvo is ignored and no other Criatura is left.
    case stoppedAttack
    /// Turned the character before a Regra direcional; `creatures` is the cone's count.
    case turned(TurnDirection, creatures: Int)
    /// Cast a Regra de ataque; `creatures` is the count in its area.
    case cast(AttackRule, creatures: Int)

    public var summary: String {
        switch self {
        case let .attacked(row): "Targeting atacou a entrada \(row + 1) da Battle List"
        case let .ignored(sqm, reason): "Targeting ignorou a Criatura" + (sqm.map { " em \($0)" } ?? "") + ": \(reason.label)"
        case .stoppedAttack: "Targeting parou de atacar: todas as Criaturas ignoradas"
        case let .turned(direction, creatures): "Targeting virou para o \(direction.label) (\(creatures) Criatura\(creatures == 1 ? "" : "s"))"
        case let .cast(rule, creatures): "Targeting apertou \(rule.hotkey): \(rule.summary) (\(creatures) Criatura\(creatures == 1 ? "" : "s"))"
        }
    }
}

/// What one decision step saw and did, for the UI, the Log and the Cavebot.
public struct TargetingStatus: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// An Alvo is marked and being fought.
        case attacking
        /// No Alvo yet: an entry was (or is about to be) clicked.
        case choosing
        /// The Battle List is empty.
        case noCreatures
        /// Every entry of the Battle List is a Criatura ignorada.
        case allIgnored
        /// Read, but keys and clicks would go to another app.
        case outOfFocus
        case battleListNotFound
        case off

        public var message: String {
            switch self {
            case .attacking: "Atacando"
            case .choosing: "Escolhendo Alvo"
            case .noCreatures: "Sem Criaturas"
            case .allIgnored: "Todas as Criaturas ignoradas"
            case .outOfFocus: "Tibia fora de foco"
            case .battleListNotFound: "Battle List não encontrada"
            case .off: "Desligado"
            }
        }
    }

    public var state: State
    /// Whether the Targeting has work (an Alvo, a Criatura to attack, a Corpo com loot): while it
    /// does, the Cavebot doesn't walk.
    public var busy: Bool
    /// The Alvo's entry in the Battle List and its sqm on screen, when marked.
    public var alvo: BattleListEntry?
    public var alvoSqm: SqmOffset?
    public var harmony: Int?
    /// What was done in this step, in order.
    public var actions: [TargetingAction]

    public var message: String { state.message }

    public init(state: State, busy: Bool = false, alvo: BattleListEntry? = nil, alvoSqm: SqmOffset? = nil, harmony: Int? = nil, actions: [TargetingAction] = []) {
        self.state = state
        self.busy = busy
        self.alvo = alvo
        self.alvoSqm = alvoSqm
        self.harmony = harmony
        self.actions = actions
    }
}

/// The Targeting's decision, one step per frame. Keyboard, mouse and clock are injected so it
/// runs without the game.
public struct TargetingDecision {
    private let keyboard: (String) -> Bool
    private let mouse: (CGPoint) -> Bool
    private let clock: () -> Date
    /// HP (0…1) of the Alvo the last time one was marked. Kept after the Alvo leaves the Battle
    /// List: low means it died (Quick Loot), high means it walked off the screen.
    public private(set) var lastAlvoHp: Double?
    /// Last click on the Battle List (or press of the stop key): Tibia needs a moment to mark the
    /// Alvo, and a second click on the Alvo would stop the attack.
    private var lastTargetInput: Date?
    /// Sqm of the Criaturas ignoradas, until their time is up.
    private var ignored: [IgnoredPlace] = []
    /// Rows of the Battle List whose Criatura turned out ignored. The Battle List has no
    /// positions, so an entry is only matched to its sqm once it's marked as the Alvo; before
    /// that, its row is all there is.
    private var rejectedRows: Set<Int> = []
    private var rejectedRowsCount = 0
    /// The fight with the current Alvo.
    private var fight: Fight?
    /// Last use of the Canal ataque, and of each Regra de ataque by id.
    private var lastAttack: Date?
    private var lastCast: [UUID: Date] = [:]
    /// Side the character was turned to in the previous step, and in this one.
    private var facing: TurnDirection?
    private var turned: TurnDirection?

    /// Where a Criatura was: a sqm of the map when the character was located, else a sqm of the
    /// screen relative to the character.
    enum Place: Equatable {
        case map(Position)
        case screen(SqmOffset)

        init(_ sqm: SqmOffset, position: Position?) {
            self = position.map { .map($0.offset(dx: sqm.dx, dy: sqm.dy)) } ?? .screen(sqm)
        }

        /// Same sqm give or take one: a Criatura steps around while it's fought.
        func isNear(_ other: Place) -> Bool {
            switch (self, other) {
            case let (.map(a), .map(b)): a.z == b.z && a.chebyshev(to: b) <= 1
            case let (.screen(a), .screen(b)): max(abs(a.dx - b.dx), abs(a.dy - b.dy)) <= 1
            default: false
            }
        }
    }

    struct IgnoredPlace {
        var place: Place
        var until: Date
    }

    struct Fight {
        /// HP of the Alvo at the last reading, and when it last went down.
        var lastHp: Double
        var lastDrop: Date
        /// Last place the Alvo was seen.
        var place: Place?
        var pathChecked = false
    }

    /// Seconds to wait for the Alvo marker after clicking an entry.
    static let markWait: TimeInterval = 1

    /// - Parameters:
    ///   - keyboard: presses a hotkey; false when it couldn't.
    ///   - mouse: left-clicks a point in captured window pixels (the space of the readings);
    ///     false when it couldn't.
    ///   - clock: the current instant.
    public init(keyboard: @escaping (String) -> Bool, mouse: @escaping (CGPoint) -> Bool, clock: @escaping () -> Date) {
        self.keyboard = keyboard
        self.mouse = mouse
        self.clock = clock
    }

    public mutating func step(reading: TargetingReading, tibiaFocused: Bool, config: TargetingConfig) -> TargetingStatus {
        // A turn only counts for the step right after it.
        facing = turned
        turned = nil
        guard let battleList = reading.battleList else { return TargetingStatus(state: .battleListNotFound, harmony: reading.harmony) }
        let now = clock()
        let entries = battleList.entries
        forgetExpired(now: now, entryCount: entries.count)
        var status = TargetingStatus(state: .noCreatures, harmony: reading.harmony)
        let alvoRow = entries.firstIndex(where: \.isAlvo)
        let alvoSqm = reading.creatures?.target
        if let alvoRow {
            status.alvo = entries[alvoRow]
            status.alvoSqm = alvoSqm
            lastAlvoHp = entries[alvoRow].hp
        }

        // Keys and clicks only go to Tibia through the frontmost app; it's never brought to the
        // front. What's busy still follows the reading, so the Cavebot doesn't walk over a fight.
        guard tibiaFocused else {
            status.state = .outOfFocus
            status.busy = entries.indices.contains { row in
                row == alvoRow ? !isIgnoredAlvo(row: row, sqm: alvoSqm, position: reading.position) : !rejectedRows.contains(row)
            }
            return status
        }

        if let alvoRow {
            let alvo = entries[alvoRow]
            var isIgnored = isIgnoredAlvo(row: alvoRow, sqm: alvoSqm, position: reading.position)
            if !isIgnored, let reason = track(alvo, sqm: alvoSqm, reading: reading, noDamageTimeout: config.noDamageTimeout, now: now) {
                status.actions.append(.ignored(sqm: alvoSqm, reason: reason))
                if let place = fight?.place { ignored.append(IgnoredPlace(place: place, until: now + config.ignoredDuration)) }
                isIgnored = true
            }
            if isIgnored {
                rejectedRows.insert(alvoRow)
                fight = nil
                attackNextOrStop(entries, config: config, now: now, status: &status)
                return status
            }
            // The Alvo is kept while it's in the Battle List: no switching in the middle of a fight.
            rejectedRows.remove(alvoRow)
            status.state = .attacking
            status.busy = true
            castAttackRule(reading: reading, config: config, now: now, status: &status)
            return status
        }

        fight = nil
        guard !entries.isEmpty else { return status }
        attackNextOrStop(entries, config: config, now: now, status: &status)
        return status
    }

    // MARK: - Regras de ataque

    /// Presses the hotkey of the first matching Regra de ataque, if the Canal ataque is free.
    /// Only called with an Alvo.
    private mutating func castAttackRule(reading: TargetingReading, config: TargetingConfig, now: Date, status: inout TargetingStatus) {
        if let lastAttack, now.timeIntervalSince(lastAttack) < config.attackCooldown { return }
        let creatures = reading.creatures?.creatures ?? []
        let side = Self.bestSide(creatures: creatures, alvo: reading.creatures?.target)
        for rule in config.rules {
            let count = rule.area == .direcional ? side.creatures : Self.count(rule.area, creatures: creatures)
            guard matches(rule, count: count, reading: reading, now: now) else { continue }
            // Which way the character faces isn't read: it's turned right before each wave, and
            // the wave goes out in the next step.
            if rule.area == .direcional, facing != side.direction {
                if keyboard(config.turnKeys[side.direction]) {
                    turned = side.direction
                    status.actions.append(.turned(side.direction, creatures: count))
                }
                return
            }
            if keyboard(rule.hotkey) {
                lastAttack = now
                lastCast[rule.id] = now
                status.actions.append(.cast(rule, creatures: count))
            }
            return
        }
    }

    /// Criaturas in the rule's area, with an Alvo marked.
    static func count(_ area: AttackArea, creatures: [SqmOffset]) -> Int {
        switch area {
        case .alvo: 1
        case .aoRedor: creatures.filter { max(abs($0.dx), abs($0.dy)) == 1 }.count
        case .direcional: bestSide(creatures: creatures, alvo: nil).creatures
        }
    }

    /// How far a directional spell reaches, in sqm.
    static let coneReach = 3

    /// Criaturas in the cone of a side: the sqm where that side dominates (|dy| ≥ |dx| for
    /// north and south, |dx| ≥ |dy| for east and west), up to `coneReach` sqm away. A diagonal
    /// sqm belongs to both sides.
    public static func cone(_ side: TurnDirection, creatures: [SqmOffset]) -> Int {
        creatures.filter { Self.isInCone(side, $0) }.count
    }

    static func isInCone(_ side: TurnDirection, _ sqm: SqmOffset) -> Bool {
        let (along, across): (Int, Int) = switch side {
        case .north: (-sqm.dy, sqm.dx)
        case .south: (sqm.dy, sqm.dx)
        case .east: (sqm.dx, sqm.dy)
        case .west: (-sqm.dx, sqm.dy)
        }
        return along > 0 && along <= coneReach && along >= abs(across)
    }

    /// The side with the most Criaturas; a tie goes to the Alvo's side.
    static func bestSide(creatures: [SqmOffset], alvo: SqmOffset?) -> (direction: TurnDirection, creatures: Int) {
        let counts = TurnDirection.allCases.map { ($0, cone($0, creatures: creatures)) }
        let most = counts.map(\.1).max() ?? 0
        let tied = counts.filter { $0.1 == most }
        return tied.first { side in alvo.map { isInCone(side.0, $0) } ?? false } ?? tied[0]
    }

    /// Whether the rule fires (the Canal ataque aside): Mana and Harmonia it needs must be read.
    private func matches(_ rule: AttackRule, count: Int, reading: TargetingReading, now: Date) -> Bool {
        guard rule.enabled, rule.hasValidHotkey, count >= rule.minCreatures else { return false }
        if let minMana = rule.minMana, (reading.mana ?? -1) * 100 < minMana { return false }
        if let minHarmony = rule.minHarmony, (reading.harmony ?? -1) < minHarmony { return false }
        if let last = lastCast[rule.id], now.timeIntervalSince(last) < rule.cooldown { return false }
        return true
    }

    // MARK: - Alvo

    /// Clicks the first entry not known to be a Criatura ignorada; with none left, stops attacking
    /// the Alvo, if one is marked.
    private mutating func attackNextOrStop(_ entries: [BattleListEntry], config: TargetingConfig, now: Date, status: inout TargetingStatus) {
        if let row = entries.indices.first(where: { !rejectedRows.contains($0) }) {
            status.state = .choosing
            status.busy = true
            if canClickBattleList(now: now), mouse(center(of: entries[row].rect)) {
                lastTargetInput = now
                status.actions.append(.attacked(row: row))
            }
            return
        }
        status.state = .allIgnored
        if entries.contains(where: \.isAlvo), canClickBattleList(now: now), keyboard(config.stopAttackHotkey) {
            lastTargetInput = now
            status.actions.append(.stoppedAttack)
        }
    }

    /// Whether the marked Alvo is a Criatura ignorada: by its sqm when it's on screen, else by
    /// its row.
    private func isIgnoredAlvo(row: Int, sqm: SqmOffset?, position: Position?) -> Bool {
        guard let sqm else { return rejectedRows.contains(row) }
        let place = Place(sqm, position: position)
        return ignored.contains { $0.place.isNear(place) }
    }

    /// Follows the fight with the Alvo; returns why it must be ignored, if it must.
    private mutating func track(_ alvo: BattleListEntry, sqm: SqmOffset?, reading: TargetingReading, noDamageTimeout: TimeInterval, now: Date) -> IgnoreReason? {
        var fight = self.fight ?? Fight(lastHp: alvo.hp, lastDrop: now)
        defer { self.fight = fight }
        if let sqm { fight.place = Place(sqm, position: reading.position) }
        // The A* runs once per fight, as soon as the Alvo's sqm and the character's are known.
        if !fight.pathChecked, let sqm, let position = reading.position, let floor = reading.floor, floor.z == position.z {
            fight.pathChecked = true
            let goal = position.offset(dx: sqm.dx, dy: sqm.dy)
            if Pathfinder.findPath(on: floor, from: position, to: goal) == nil { return .noPath }
        }
        // A drop of a point or more counts as damage; less is the reading's noise.
        if alvo.hp < fight.lastHp - 0.01 { fight.lastDrop = now }
        fight.lastHp = alvo.hp
        if now.timeIntervalSince(fight.lastDrop) >= noDamageTimeout { return .noDamage }
        return nil
    }

    /// Ignored sqm past their time are forgotten, and with them the rows matched to them; rows
    /// are also forgotten when the Battle List changes size, since they may now be other Criaturas.
    private mutating func forgetExpired(now: Date, entryCount: Int) {
        let before = ignored.count
        ignored.removeAll { $0.until <= now }
        if ignored.count != before || entryCount != rejectedRowsCount { rejectedRows = [] }
        rejectedRowsCount = entryCount
    }

    private func canClickBattleList(now: Date) -> Bool {
        lastTargetInput.map { now.timeIntervalSince($0) >= Self.markWait } ?? true
    }

    private func center(of rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
}
