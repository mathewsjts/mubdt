import CoreGraphics
import Foundation

/// Everything the Targeting read in one frame. Only the Battle List is required; the rest makes
/// the decision better when it's there.
public struct TargetingReading {
    /// Who exists, in which order, and which entry is the Alvo; nil when the window wasn't found.
    public var battleList: BattleListReading?
    /// Criaturas and the Alvo's sqm in the Área do jogo; nil without the Área do jogo.
    public var creatures: CreatureReading?
    /// Corpos com loot in the Área do jogo, nearest first.
    public var corpses: [SqmOffset]
    /// The Área do jogo (15×11 sqm) in captured window pixels, where Criaturas and corpses were
    /// read; needed to click a corpse's sqm. Nil without it.
    public var gameArea: CGRect?
    /// Harmonia, 0…5; nil when the row wasn't found.
    public var harmony: Int?
    /// Mana as a fraction from 0 to 1 (`VitalsReader`); nil when the bars weren't read.
    public var mana: Double?
    /// The character on the map; nil when the minimap wasn't located.
    public var position: Position?
    /// The floor the character is on, for the A* check; nil when it isn't loaded.
    public var floor: FloorMap?

    public init(battleList: BattleListReading?, creatures: CreatureReading? = nil, corpses: [SqmOffset] = [], gameArea: CGRect? = nil, harmony: Int? = nil, mana: Double? = nil, position: Position? = nil, floor: FloorMap? = nil) {
        self.battleList = battleList
        self.creatures = creatures
        self.corpses = corpses
        self.gameArea = gameArea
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
    /// Pressed Quick Loot next to the Corpo com loot on `corpse`, or, when nil, because the Alvo died.
    case quickLoot(corpse: SqmOffset?)
    /// Clicked the sqm of the Corpo com loot on `corpse` to walk next to it.
    case walkedToCorpse(SqmOffset)
    /// Gave up on the Corpo com loot on `corpse`: its ring stayed after every attempt.
    case gaveUpCorpse(SqmOffset)

    public var summary: String {
        switch self {
        case let .attacked(row): "Targeting atacou a entrada \(row + 1) da Battle List"
        case let .ignored(sqm, reason): "Targeting ignorou a Criatura" + (sqm.map { " em \($0)" } ?? "") + ": \(reason.label)"
        case .stoppedAttack: "Targeting parou de atacar: todas as Criaturas ignoradas"
        case let .turned(direction, creatures): "Targeting virou para o \(direction.label) (\(creatures) Criatura\(creatures == 1 ? "" : "s"))"
        case let .cast(rule, creatures): "Targeting apertou \(rule.hotkey): \(rule.summary) (\(creatures) Criatura\(creatures == 1 ? "" : "s"))"
        case let .quickLoot(corpse): "Targeting apertou Quick Loot" + (corpse.map { " no corpo em \($0)" } ?? ": o Alvo morreu")
        case let .walkedToCorpse(corpse): "Targeting clicou no corpo em \(corpse) para andar até ele"
        case let .gaveUpCorpse(corpse): "Targeting desistiu do corpo em \(corpse)"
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
        /// The fight is over and a Corpo com loot is pending.
        case looting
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
            case .looting: "Pegando loot"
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
    /// The Criaturas ignoradas, until their time is up.
    private var ignored: [Ignored] = []
    /// Rows of the Battle List whose Criatura turned out ignored. The Battle List has no
    /// positions, so an entry is only matched to its sqm once it's marked as the Alvo; before
    /// that, its row is all there is. Forgotten when the list changes size; an Alvo ignored
    /// without its sqm is remembered by its entry instead (`EntryMark`).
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
    /// Last press of Quick Loot, and last click to walk to a corpse.
    private var lastQuickLoot: Date?
    private var lastWalk: Date?
    /// What was tried on each Corpo com loot, and the corpses given up on.
    private var corpseTries: [Place: CorpseTries] = [:]
    private var givenUpCorpses: Set<Place> = []

    /// Where a Criatura or a corpse was: a sqm of the map when the character was located, else a
    /// sqm of the screen relative to the character.
    enum Place: Hashable {
        case map(Position)
        case screen(SqmOffset)

        init(_ sqm: SqmOffset, position: Position?) {
            self = position.map { .map($0.offset(dx: sqm.dx, dy: sqm.dy)) } ?? .screen(sqm)
        }

        /// Same sqm give or take one: a Criatura steps around while it's fought.
        func isNear(_ other: Place) -> Bool {
            distance(to: other).map { $0 <= 1 } ?? false
        }

        /// Sqm between two places on the same floor, diagonals counting one; nil when they can't
        /// be compared (one on the map and the other on screen, or another floor).
        func distance(to other: Place) -> Int? {
            switch (self, other) {
            case let (.map(a), .map(b)): a.z == b.z ? a.chebyshev(to: b) : nil
            case let (.screen(a), .screen(b)): a.chebyshev(to: b)
            default: nil
            }
        }
    }

    /// A Criatura ignorada, until its time is up.
    struct Ignored {
        enum Mark {
            /// Where it was on the map (or on screen): what's remembered whenever the Alvo's sqm
            /// was read during the fight.
            case place(Place)
            /// Its entry, when the Alvo's red square was never read during the fight.
            case entry(EntryMark)
        }

        var mark: Mark
        var until: Date
    }

    /// An entry of the Battle List told apart without its sqm, so it stays ignored while the list
    /// grows and shrinks: by its HP (a Criatura ignored for not losing HP keeps it; without its
    /// sqm there's no A* check, so that's the only reason) and, among the entries with that HP,
    /// by its order from the top. That's as far as the Battle List goes without names: two
    /// Criaturas with the same HP (usually full) are told apart only by their order, so a new one
    /// listed above the ignored one takes its place in the count until the time ignored is up
    /// (Tibia lists new Criaturas at the bottom unless the list is sorted otherwise).
    struct EntryMark {
        var hp: Double
        var rank: Int

        init(row: Int, of entries: [BattleListEntry]) {
            hp = entries[row].hp
            rank = Self.rank(of: row, in: entries)
        }

        func matches(row: Int, of entries: [BattleListEntry]) -> Bool {
            abs(entries[row].hp - hp) <= TargetingDecision.hpNoise && Self.rank(of: row, in: entries) == rank
        }

        /// How many entries above `row` have its HP.
        private static func rank(of row: Int, in entries: [BattleListEntry]) -> Int {
            entries[..<row].filter { abs($0.hp - entries[row].hp) <= TargetingDecision.hpNoise }.count
        }
    }

    struct Fight {
        /// HP of the Alvo at the last reading, and when it last went down.
        var lastHp: Double
        var lastDrop: Date
        /// Last place the Alvo was seen, and where it was in the previous step (nil when it
        /// wasn't seen then).
        var place: Place?
        var placeInLastStep: Place?
        var pathChecked = false
        /// The Alvo's row and the size of the Battle List the last time it was marked.
        var row: Int
        var entryCount: Int

        /// Whether the Alvo's entry is still in the Battle List after its marker went away (Esc,
        /// Tibia lost the target): the list didn't shrink and its row still holds its HP. The
        /// Battle List has no names, so an entry that left while another came in at its row with
        /// the same HP looks like it stayed.
        func isStillListed(in entries: [BattleListEntry]) -> Bool {
            entries.count >= entryCount && entries.indices.contains(row)
                && abs(entries[row].hp - lastHp) <= TargetingDecision.hpNoise
        }

        /// Whether the marked entry is still this fight's Alvo, when the marker went to another
        /// Criatura without a step in between (the player clicked it): a Criatura doesn't heal
        /// much between two readings, nor move more than a sqm or two (the character walks too).
        /// Rows don't tell: a Battle List sorted by distance or HP reorders during a fight.
        func isSameAlvo(hp: Double, at place: Place?) -> Bool {
            if hp > lastHp + TargetingDecision.alvoHeal { return false }
            if let place, let before = placeInLastStep, let moved = before.distance(to: place), moved > TargetingDecision.alvoStep {
                return false
            }
            return true
        }
    }

    struct CorpseTries {
        /// Presses of Quick Loot next to the corpse.
        var presses = 0
        /// Clicks on the corpse's sqm to walk there.
        var walks = 0
    }

    /// Seconds to wait for the Alvo marker after clicking an entry.
    static let markWait: TimeInterval = 1
    /// Highest last HP (0…1) at which an Alvo that left the Battle List counts as dead. A strong
    /// hit takes a big share of a weak Criatura's HP between two readings, and a Quick Loot with
    /// nothing around costs nothing, so half is "low".
    static let deathHp = 0.5
    /// Seconds to wait after a Quick Loot for the rings to go away before pressing it again.
    static let lootWait: TimeInterval = 1
    /// HP (0…1) the reading wobbles by: a drop of a point or more counts as damage.
    static let hpNoise = 0.01
    /// Most HP (0…1) the Alvo gains, and most sqm it moves on screen, between two readings;
    /// more means another Criatura is marked.
    static let alvoHeal = 0.05
    static let alvoStep = 2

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
                row == alvoRow ? !isIgnoredAlvo(row: row, of: entries, sqm: alvoSqm, position: reading.position) : !isRejected(row: row, of: entries)
            } || !pendingCorpses(reading, config: config).isEmpty
            return status
        }

        if let alvoRow {
            let alvo = entries[alvoRow]
            var isIgnored = isIgnoredAlvo(row: alvoRow, of: entries, sqm: alvoSqm, position: reading.position)
            if !isIgnored, let reason = track(alvo, row: alvoRow, of: entries, sqm: alvoSqm, reading: reading, noDamageTimeout: config.noDamageTimeout, now: now) {
                status.actions.append(.ignored(sqm: alvoSqm, reason: reason))
                let mark: Ignored.Mark = fight?.place.map { .place($0) } ?? .entry(EntryMark(row: alvoRow, of: entries))
                ignored.append(Ignored(mark: mark, until: now + config.ignoredDuration))
                isIgnored = true
            }
            if isIgnored {
                rejectedRows.insert(alvoRow)
                fight = nil
                attackNextOrLoot(entries, reading: reading, config: config, now: now, status: &status)
                return status
            }
            // The Alvo is kept while it's in the Battle List: no switching in the middle of a fight.
            rejectedRows.remove(alvoRow)
            status.state = .attacking
            status.busy = true
            castAttackRule(reading: reading, config: config, now: now, status: &status)
            return status
        }

        // The Alvo left the Battle List in the middle of a fight: with its HP low, it died. Its
        // corpse may lie where one was given up on, so every corpse gets its attempts again.
        // Unmarked but still listed, it didn't die.
        if let fight, !fight.isStillListed(in: entries), let lastAlvoHp, lastAlvoHp <= Self.deathHp {
            corpseTries = [:]
            givenUpCorpses = []
            if keyboard(config.quickLootHotkey) {
                lastQuickLoot = now
                status.actions.append(.quickLoot(corpse: nil))
            }
        }
        fight = nil
        attackNextOrLoot(entries, reading: reading, config: config, now: now, status: &status)
        return status
    }

    /// With no Alvo to keep: attacks the next Criatura, or, with none left (every one ignored, or
    /// an empty Battle List), goes to the Corpos com loot.
    private mutating func attackNextOrLoot(_ entries: [BattleListEntry], reading: TargetingReading, config: TargetingConfig, now: Date, status: inout TargetingStatus) {
        if !entries.isEmpty {
            attackNextOrStop(entries, config: config, now: now, status: &status)
            if status.state == .choosing { return }
        }
        loot(reading: reading, config: config, now: now, status: &status)
    }

    // MARK: - Loot

    /// After the fight, goes to the Corpos com loot within the radius, nearest first.
    private mutating func loot(reading: TargetingReading, config: TargetingConfig, now: Date, status: inout TargetingStatus) {
        for corpse in pendingCorpses(reading, config: config) {
            let place = Place(corpse, position: reading.position)
            let adjacent = Self.distance(corpse) <= 1
            var tries = corpseTries[place, default: CorpseTries()]
            // Quick Loot loots every corpse around and its ring takes a moment to go away; a
            // click makes the character walk for a moment.
            let last = adjacent ? lastQuickLoot : lastWalk
            if let last, now.timeIntervalSince(last) < Self.lootWait {
                status.state = .looting
                status.busy = true
                return
            }
            if (adjacent ? tries.presses : tries.walks) >= config.corpseAttempts {
                givenUpCorpses.insert(place)
                status.actions.append(.gaveUpCorpse(corpse))
                continue
            }
            status.state = .looting
            status.busy = true
            if adjacent, keyboard(config.quickLootHotkey) {
                lastQuickLoot = now
                tries.presses += 1
                status.actions.append(.quickLoot(corpse: corpse))
            } else if !adjacent, let gameArea = reading.gameArea, mouse(GameGrid(area: gameArea).center(of: corpse)) {
                lastWalk = now
                tries.walks += 1
                status.actions.append(.walkedToCorpse(corpse))
            }
            corpseTries[place] = tries
            return
        }
    }

    /// The Corpos com loot still to go to, nearest first: within the radius, not given up on, and
    /// next to the character or clickable (without the Área do jogo there's no sqm to click).
    private func pendingCorpses(_ reading: TargetingReading, config: TargetingConfig) -> [SqmOffset] {
        reading.corpses.filter { corpse in
            Self.distance(corpse) <= config.corpseRadius
                && (Self.distance(corpse) <= 1 || reading.gameArea != nil)
                && !givenUpCorpses.contains(Place(corpse, position: reading.position))
        }
    }

    /// Sqm between the character and `sqm`, diagonals counting one.
    static func distance(_ sqm: SqmOffset) -> Int { max(abs(sqm.dx), abs(sqm.dy)) }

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
        if let row = entries.indices.first(where: { !isRejected(row: $0, of: entries) }) {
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

    /// Whether the entry on `row` is known to be a Criatura ignorada before it's marked: by its
    /// row, or by the entry of an Alvo ignored without its sqm.
    private func isRejected(row: Int, of entries: [BattleListEntry]) -> Bool {
        rejectedRows.contains(row) || ignored.contains { ignored in
            if case let .entry(mark) = ignored.mark { mark.matches(row: row, of: entries) } else { false }
        }
    }

    /// Whether the marked Alvo is a Criatura ignorada: by its sqm when it's on screen, else as
    /// any entry before it's marked.
    private func isIgnoredAlvo(row: Int, of entries: [BattleListEntry], sqm: SqmOffset?, position: Position?) -> Bool {
        guard let sqm else { return isRejected(row: row, of: entries) }
        let place = Place(sqm, position: position)
        return ignored.contains { ignored in
            if case let .place(ignoredPlace) = ignored.mark { ignoredPlace.isNear(place) } else { false }
        }
    }

    /// Follows the fight with the Alvo; returns why it must be ignored, if it must.
    private mutating func track(_ alvo: BattleListEntry, row: Int, of entries: [BattleListEntry], sqm: SqmOffset?, reading: TargetingReading, noDamageTimeout: TimeInterval, now: Date) -> IgnoreReason? {
        let place = sqm.map { Place($0, position: reading.position) }
        // The time without damage counts from the start of the attack on this Alvo.
        if let current = self.fight, !current.isSameAlvo(hp: alvo.hp, at: place) { self.fight = nil }
        var fight = self.fight ?? Fight(lastHp: alvo.hp, lastDrop: now, row: row, entryCount: entries.count)
        fight.row = row
        fight.entryCount = entries.count
        fight.placeInLastStep = place
        defer { self.fight = fight }
        if let place { fight.place = place }
        // The A* runs once per fight, as soon as the Alvo's sqm and the character's are known.
        // Past the map data it can't tell: nothing is ignored for it, and it's tried again.
        if !fight.pathChecked, let sqm, let position = reading.position, let floor = reading.floor, floor.z == position.z {
            let result = Pathfinder.search(on: floor, from: position, to: position.offset(dx: sqm.dx, dy: sqm.dy))
            fight.pathChecked = result != .unknown
            if result == .noPath { return .noPath }
        }
        // A drop of a point or more counts as damage; less is the reading's noise.
        if alvo.hp < fight.lastHp - Self.hpNoise { fight.lastDrop = now }
        fight.lastHp = alvo.hp
        if now.timeIntervalSince(fight.lastDrop) >= noDamageTimeout { return .noDamage }
        return nil
    }

    /// Criaturas ignoradas past their time are forgotten, and with them the rows matched to them;
    /// rows are also forgotten when the Battle List changes size, since they may now be other
    /// Criaturas (the ones ignored by entry are still told apart by their `EntryMark`).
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
