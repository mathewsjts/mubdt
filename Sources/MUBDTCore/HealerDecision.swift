import Foundation

/// What one decision step saw and did, for the UI and the Log.
public struct HealerStatus: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// Bars read and Tibia in front: rules may fire.
        case watching
        /// Bars read, but keys would go to another app.
        case outOfFocus
        /// No reading: window minimized or missing, login screen, character dead, menu over the bars.
        case barsNotFound
        case off

        public var message: String {
            switch self {
            case .watching: "Vigiando HP e Mana"
            case .outOfFocus: "Tibia fora de foco"
            case .barsNotFound: "barras não encontradas"
            case .off: "Desligado"
            }
        }
    }

    /// Fractions from 0 to 1; nil when the bars weren't read.
    public var hp: Double?
    public var mana: Double?
    public var state: State
    /// Rules whose hotkey was pressed in this step.
    public var fired: [CureRule]

    public var message: String { state.message }

    public init(hp: Double? = nil, mana: Double? = nil, state: State, fired: [CureRule] = []) {
        self.hp = hp
        self.mana = mana
        self.state = state
        self.fired = fired
    }
}

/// The Healer's decision, one step per reading of the bars. The keyboard and the clock are
/// injected so it can run without the game.
public struct HealerDecision {
    private let keyboard: (String) -> Bool
    private let clock: () -> Date
    private var lastUse: [HealChannel: Date] = [:]

    /// - Parameters:
    ///   - keyboard: presses a hotkey; false when it couldn't.
    ///   - clock: the current instant.
    public init(keyboard: @escaping (String) -> Bool, clock: @escaping () -> Date) {
        self.keyboard = keyboard
        self.clock = clock
    }

    /// For each Canal whose cooldown has passed, presses the hotkey of its first matching rule.
    /// Nothing is pressed without a reading or with Tibia out of focus.
    public mutating func step(reading: VitalsReading?, tibiaFocused: Bool, config: HealerConfig) -> HealerStatus {
        guard let reading else { return HealerStatus(state: .barsNotFound) }
        var status = HealerStatus(hp: reading.hp, mana: reading.mana, state: .watching)
        // Keys only go to Tibia through the frontmost app; it's never brought to the front.
        guard tibiaFocused else {
            status.state = .outOfFocus
            return status
        }
        let now = clock()
        for channel in HealChannel.allCases {
            if let last = lastUse[channel], now.timeIntervalSince(last) < config.cooldown(for: channel) { continue }
            guard let rule = config.rules.first(where: { $0.channel == channel && $0.matches(reading) }) else { continue }
            if keyboard(rule.hotkey) {
                lastUse[channel] = now
                status.fired.append(rule)
            }
        }
        return status
    }
}
