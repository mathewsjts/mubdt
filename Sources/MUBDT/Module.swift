import Foundation
import MUBDTCore

/// A screen in the sidebar. Modules act in the game; tools support them. A new module is one
/// more case here plus its screen in `ContentView`.
enum Module: String, CaseIterable, Identifiable {
    case cavebot, healer, targeting, calibration, log

    enum Group { case modules, tools }

    var id: Self { self }

    var group: Group {
        switch self {
        case .cavebot, .healer, .targeting: .modules
        case .calibration, .log: .tools
        }
    }

    var title: String {
        switch self {
        case .cavebot: "Cavebot"
        case .healer: "Healer"
        case .targeting: "Targeting"
        case .calibration: "Calibração"
        case .log: "Log"
        }
    }

    var symbol: String {
        switch self {
        case .cavebot: "map"
        case .healer: "cross.case.fill"
        case .targeting: "target"
        case .calibration: "viewfinder"
        case .log: "list.bullet.rectangle"
        }
    }

    static func cases(in group: Group) -> [Module] { allCases.filter { $0.group == group } }
}

/// HP and Mana as the meters show them: live, old (gray, "Última leitura há 12 s") or missing.
struct VitalsDisplay {
    var hp: Double?
    var mana: Double?
    var stale = false
    /// Under the meters when the reading isn't live.
    var note: String?
}

extension AppState {
    var hasAllPermissions: Bool { hasScreenPermission && hasAccessibilityPermission }

    /// The state of a module for the sidebar dot, the status panel and its header; nil for tools.
    func status(of module: Module) -> ModuleStatus? {
        switch module {
        case .cavebot: cavebotStatus
        case .healer: healerModuleStatus
        case .targeting: targetingModuleStatus
        case .calibration, .log: nil
        }
    }

    var cavebotStatus: ModuleStatus {
        switch status.mode {
        case .walk: ModuleStatus(text: "Andando", tone: .active)
        case .track: ModuleStatus(text: "Rastreando", tone: .active)
        case nil: ModuleStatus(text: "Parado", tone: .neutral)
        }
    }

    /// The Cavebot's message, or what it's waiting for while stopped.
    var cavebotMessage: String {
        if isRunning, !status.message.isEmpty { return status.message }
        if !hasAllPermissions { return "Aguardando permissões do macOS" }
        if script.waypoints.isEmpty { return "O script não tem waypoints" }
        return "Pronto para iniciar"
    }

    var healerModuleStatus: ModuleStatus {
        guard healerOn else { return ModuleStatus(text: "Desligado", tone: .neutral) }
        switch healerStatus.state {
        case .watching: return ModuleStatus(text: "Curando", tone: .active)
        case .outOfFocus: return ModuleStatus(text: "Tibia fora de foco", tone: .attention)
        case .barsNotFound: return ModuleStatus(text: "Barras não encontradas", tone: .failure)
        case .off: return ModuleStatus(text: "Ligando…", tone: .neutral)
        }
    }

    func vitalsDisplay(at now: Date) -> VitalsDisplay {
        if healerOn {
            if healerStatus.state == .barsNotFound { return VitalsDisplay(note: "Sem leitura") }
            if let hp = healerStatus.hp, let mana = healerStatus.mana { return VitalsDisplay(hp: hp, mana: mana) }
        }
        guard let last = lastVitals else { return VitalsDisplay(note: "Sem leitura") }
        let seconds = max(0, Int(now.timeIntervalSince(last.date)))
        let ago = seconds < 60 ? "\(seconds) s" : "\(seconds / 60) min"
        return VitalsDisplay(hp: last.hp, mana: last.mana, stale: true, note: "Última leitura há \(ago)")
    }

    /// The toolbar's subtitle for each screen.
    func subtitle(of module: Module) -> String {
        switch module {
        case .cavebot:
            var parts = [script.name, Format.count(script.waypoints.count, "waypoint", "waypoints")]
            if script.loop { parts.append("Loop") }
            return parts.joined(separator: " · ")
        case .healer:
            let rules = config.healer.rules
            let active = rules.filter(\.enabled).count
            return Format.count(rules.count, "regra", "regras") + " · " + Format.count(active, "ativa", "ativas")
        case .targeting:
            let rules = config.targeting.rules
            let active = rules.filter(\.enabled).count
            return Format.count(rules.count, "regra", "regras") + " · " + Format.count(active, "ativa", "ativas")
        case .calibration:
            guard let frame = calibrationFrame else { return "Sem captura" }
            return "\(Int(frame.windowFrame.width)) × \(Int(frame.windowFrame.height))"
        case .log:
            return Format.count(logs.count, "linha", "linhas")
        }
    }

    /// "Não salvo em arquivo", "newhaven.json", "newhaven.json · editado, não salvo"
    var scriptFileStatus: String {
        guard let url = scriptURL else { return "Não salvo em arquivo" }
        return scriptEdited ? "\(url.lastPathComponent) · editado, não salvo" : url.lastPathComponent
    }

    /// The waypoint the Cavebot is walking to, if it's walking.
    var currentWaypointIndex: Int? {
        isRunning && status.mode == .walk ? status.waypointIndex : nil
    }
}
