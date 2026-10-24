import Foundation

/// What one decision step saw and did, for the UI and the Log.
public struct HealerStatus: Equatable, Sendable {
    /// Fractions from 0 to 1; nil when the bars weren't read.
    public var hp: Double?
    public var mana: Double?
    public var message: String
    /// Rules whose hotkey was pressed in this step.
    public var fired: [CureRule]

    public init(hp: Double? = nil, mana: Double? = nil, message: String = "", fired: [CureRule] = []) {
        self.hp = hp
        self.mana = mana
        self.message = message
        self.fired = fired
    }
}

/// The Healer's decision, one step per reading of the bars. The keyboard and the clock are
/// injected so it can run without the game.
public struct HealerDecision {
    public static let barsNotFound = "barras não encontradas"
    public static let outOfFocus = "Tibia fora de foco"
    public static let watching = "Vigiando HP e Mana"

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
        guard let reading else { return HealerStatus(message: Self.barsNotFound) }
        var status = HealerStatus(hp: reading.hp, mana: reading.mana, message: Self.watching)
        // Keys only go to Tibia through the frontmost app; it's never brought to the front.
        guard tibiaFocused else {
            status.message = Self.outOfFocus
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
