import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI
import MUBDTCore
import UniformTypeIdentifiers

/// Who wrote a line of the Log; the Log filters by it.
enum LogModule: String, CaseIterable {
    case cavebot = "Cavebot"
    case healer = "Healer"
    case targeting = "Targeting"
    case system = "Sistema"
}

struct LogLine: Identifiable {
    let id = UUID()
    let date = Date()
    let text: String
    var module = LogModule.system
    /// The bot couldn't do something; shown in red.
    var isError = false
}

/// HP and Mana from the Healer's last reading, kept after it stops or loses the bars.
struct VitalsSnapshot {
    let hp: Double
    let mana: Double
    let date: Date
}

/// A hotkey the Healer pressed, for "Últimas ações".
struct HealerAction: Identifiable {
    let id = UUID()
    let date: Date
    /// Position of the rule in the list when it fired (its priority).
    let ruleNumber: Int
    let hotkey: String
    let channel: HealChannel
}

@MainActor
final class AppState: ObservableObject {
    static let supportDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MUBDT")

    @Published var script: Script {
        didSet {
            bot.update(script: script)
            saveCurrentScript()
            scriptEdited = true
        }
    }
    /// Changed since it was last opened or saved to a file.
    @Published var scriptEdited = false
    @Published var config: BotConfig {
        didSet {
            bot.update(config: config)
            healer.update(config: config)
            targeting.update(config: config)
            if let data = try? JSONEncoder().encode(config) { UserDefaults.standard.set(data, forKey: "botConfig") }
            if config.vitalsAreas != oldValue.vitalsAreas { readCalibrationVitals() }
            if config.gameRect != oldValue.gameRect || config.targeting.battleListArea != oldValue.targeting.battleListArea
                || config.targeting.harmonyArea != oldValue.targeting.harmonyArea {
                readCalibrationTargeting()
            }
        }
    }
    @Published var mapSource: MapSource {
        didSet {
            guard mapSource != oldValue else { return }
            if let data = try? JSONEncoder().encode(mapSource) { UserDefaults.standard.set(data, forKey: "mapSource") }
            rebuildStore()
        }
    }

    /// The screen shown next to the sidebar. `open MUBDT.app --args -module healer` opens on
    /// another screen, for screenshots.
    @Published var module = UserDefaults.standard.string(forKey: "module").flatMap(Module.init(rawValue:)) ?? .cavebot
    @Published var status = BotStatus()
    @Published var logs: [LogLine] = []
    @Published var selection: UUID?
    @Published var newWaypointKind: WaypointKind = .walk
    @Published var mapLoading: String?
    @Published var hasScreenPermission = TibiaCapturer.hasScreenRecordingPermission
    @Published var hasAccessibilityPermission = Input.hasAccessibilityPermission
    @Published var calibrationFrame: CapturedFrame? {
        didSet {
            readCalibrationVitals()
            readCalibrationTargeting()
        }
    }
    /// HP and Mana read from the calibration frame (nil when the bars weren't found).
    @Published var calibrationVitals: VitalsReading?
    /// What the Targeting reads in the calibration frame.
    @Published var calibrationTargeting: TargetingReadout?
    /// One Targeting reading of the calibration frame at a time: it takes about a tenth of a
    /// second, as long as the "Ao vivo" frames take to arrive.
    var calibrationTargetingReading = false
    var calibrationTargetingStale = false
    @Published var calibrationGrid: MinimapGrid?
    @Published var calibrationResult: LocateResult?
    @Published var calibrationMessage = ""
    /// Refresh the calibration screenshot from the running bot's frames.
    @Published var liveCalibration = false
    @Published var scriptURL: URL?

    let map = MapController()
    /// One capture source for every module that reads the screen (Cavebot, Healer, Calibração).
    let frames: FrameSource
    /// Independent of the Cavebot and of the map source; always opens off.
    let healer: Healer
    @Published var healerStatus = HealerStatus(state: .off)
    @Published var healerOn = false
    @Published var lastVitals: VitalsSnapshot?
    /// Newest first.
    @Published var healerActions: [HealerAction] = []
    /// When each rule last fired, to highlight it in the list.
    @Published var ruleFiredAt: [UUID: Date] = [:]
    /// When a Healer or Targeting frame last refreshed the live calibration (at most every 0.2 s).
    var lastLiveCalibrationFrame = Date.distantPast
    /// Independent of the Cavebot, which waits while it's busy; always opens off.
    let targeting: Targeting
    @Published var targetingStatus = TargetingStatus(state: .off)
    @Published var targetingOn = false
    /// "Últimas ações" and the Regra de ataque that blinks.
    @Published var targetingActivity = TargetingActivity()
    private(set) var store: MapStore
    private(set) var bot: Cavebot
    private var hotKey: GlobalHotKey?
    private var healerHotKey: GlobalHotKey?
    private var targetingHotKey: GlobalHotKey?
    private var allHotKey: GlobalHotKey?

    init() {
        let defaults = UserDefaults.standard
        config = defaults.data(forKey: "botConfig").flatMap { try? JSONDecoder().decode(BotConfig.self, from: $0) } ?? BotConfig()
        mapSource = defaults.data(forKey: "mapSource").flatMap { try? JSONDecoder().decode(MapSource.self, from: $0) } ?? .tibiaMaps
        script = (try? Data(contentsOf: Self.supportDirectory.appendingPathComponent("current-script.json")))
            .flatMap { try? JSONDecoder().decode(Script.self, from: $0) } ?? Script()
        store = MapStore(source: .tibiaMaps, cacheDirectory: Self.supportDirectory.appendingPathComponent("maps"))
        let frames = FrameSource()
        self.frames = frames
        healer = Healer(frames: frames)
        let targeting = Targeting(frames: frames)
        self.targeting = targeting
        bot = Cavebot(store: store, frames: frames, targetingBusy: { targeting.isBusy })
        rebuildStore()
        installHotkey()
        setUpHealer()
        setUpTargeting()
        // `open MUBDT.app --args -module calibration -calibrationScreenshot shot.png` opens with a
        // saved screenshot in the Calibração, for screenshots of the overlays.
        if let path = defaults.string(forKey: "calibrationScreenshot") {
            loadCalibrationScreenshot(URL(fileURLWithPath: path))
        }
    }

    // MARK: - Maps

    private func rebuildStore() {
        bot.stop()
        store = MapStore(source: mapSource, cacheDirectory: Self.supportDirectory.appendingPathComponent("maps"))
        let bot = Cavebot(store: store, frames: frames, targetingBusy: { [targeting] in targeting.isBusy })
        self.bot = bot
        targeting.update(map: store) { [weak bot] in
            guard let bot, bot.isRunning else { return .notFollowing }
            return .following(bot.currentPosition)
        }
        bot.update(script: script)
        bot.update(config: config)
        bot.onStatus = { [weak self] status in self?.receive(status) }
        bot.onLog = { [weak self] text in self?.log(text, module: .cavebot) }
        map.store = store
        loadFloor(map.floor)
        Task { [store] in
            // Warm up the floors used most so floor changes and global searches are instant.
            for z in [7, 8, 6, 9, 5, 10, 11, 4, 12, 3, 13, 14, 15, 2, 1, 0] { _ = try? await store.floor(z) }
        }
    }

    func loadFloor(_ z: Int) {
        guard store.cached(z) == nil else {
            map.redraw()
            return
        }
        mapLoading = "Carregando andar \(z)…"
        Task { [store] in
            do {
                _ = try await store.floor(z)
                if store === self.store { mapLoading = nil }
            } catch {
                mapLoading = error.localizedDescription
                log(error.localizedDescription, isError: true)
            }
            map.redraw()
        }
    }

    func clearMapCache() {
        try? store.clearDownloadCache()
        rebuildStore()
    }

    // MARK: - Bot

    var isRunning: Bool { status.mode != nil }

    func startWalking() {
        refreshPermissions()
        guard hasAccessibilityPermission else {
            Input.requestAccessibilityPermission()
            log("Conceda a permissão de Acessibilidade para o bot clicar", module: .cavebot, isError: true)
            return
        }
        let start = selection.flatMap { id in script.waypoints.firstIndex { $0.id == id } }
        bot.start(mode: .walk, startIndex: start)
        status.mode = .walk
    }

    func startTracking() {
        refreshPermissions()
        bot.start(mode: .track, startIndex: nil)
        status.mode = .track
    }

    func stop() {
        bot.stop()
        status.mode = nil
    }

    /// Tells the tracker where the player is (from the map's context menu).
    func setPlayerPosition(_ p: Position) {
        bot.hint(p)
        log("Posição definida manualmente: \(p)", module: .cavebot)
    }

    private func receive(_ new: BotStatus) {
        var new = new
        if new.frame != nil && calibrationFrame != nil && liveCalibration {
            calibrationFrame = new.frame
            calibrationGrid = new.grid
        }
        new.frame = nil
        if map.follow, let p = new.position, p != status.position {
            map.goTo(p, zoom: nil)
        }
        if new.mode == nil && status.mode != nil && bot.isRunning { new.mode = status.mode }
        status = new
        map.redraw()
    }

    func log(_ text: String, module: LogModule = .system, isError: Bool = false) {
        logs.append(LogLine(text: text, module: module, isError: isError))
        if logs.count > 500 { logs.removeFirst(logs.count - 500) }
    }

    func refreshPermissions() {
        hasScreenPermission = TibiaCapturer.hasScreenRecordingPermission
        hasAccessibilityPermission = Input.hasAccessibilityPermission
    }

    /// ⌃⌥P stops the bot (walking or tracking) or starts walking; ⌃⌥H turns the Healer on or
    /// off; ⌃⌥T the Targeting; ⌃⌥A all three together. All work even while Tibia is focused.
    private func installHotkey() {
        hotKey = GlobalHotKey(keyCode: kVK_ANSI_P, modifiers: controlKey | optionKey) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.isRunning {
                    self.stop()
                    self.log("Atalho ⌃⌥P: bot parado", module: .cavebot)
                } else {
                    self.log("Atalho ⌃⌥P: iniciando cavebot", module: .cavebot)
                    self.startWalking()
                }
            }
        }
        if hotKey == nil { log("Não consegui registrar o atalho ⌃⌥P (outro app já usa?)", isError: true) }

        // ⌃⌥H only toggles the Healer; ⌃⌥P above only touches the Cavebot.
        healerHotKey = GlobalHotKey(keyCode: kVK_ANSI_H, modifiers: controlKey | optionKey) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.log(self.healerOn ? "Atalho ⌃⌥H: desligando Healer" : "Atalho ⌃⌥H: ligando Healer", module: .healer)
                self.toggleHealer()
            }
        }
        if healerHotKey == nil { log("Não consegui registrar o atalho ⌃⌥H (outro app já usa?)", isError: true) }

        // ⌃⌥T only toggles the Targeting; ⌃⌥P doesn't touch it.
        targetingHotKey = GlobalHotKey(keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.log(self.targetingOn ? "Atalho ⌃⌥T: desligando Targeting" : "Atalho ⌃⌥T: ligando Targeting", module: .targeting)
                self.toggleTargeting()
            }
        }
        if targetingHotKey == nil { log("Não consegui registrar o atalho ⌃⌥T (outro app já usa?)", isError: true) }

        allHotKey = GlobalHotKey(keyCode: kVK_ANSI_A, modifiers: controlKey | optionKey) { [weak self] in
            Task { @MainActor in self?.toggleAll() }
        }
        if allHotKey == nil { log("Não consegui registrar o atalho ⌃⌥A (outro app já usa?)", isError: true) }
    }

    /// With the Healer, the Targeting and the Cavebot walking all on, turns the three off;
    /// otherwise turns on whichever is off (tracking becomes walking).
    private func toggleAll() {
        if healerOn && targetingOn && status.mode == .walk {
            log("Atalho ⌃⌥A: desligando Healer, Targeting e Cavebot")
            stopHealer()
            stopTargeting()
            stop()
            return
        }
        log("Atalho ⌃⌥A: ligando Healer, Targeting e Cavebot")
        if !healerOn { startHealer() }
        if !targetingOn { startTargeting() }
        if status.mode != .walk { startWalking() }
    }

    // MARK: - Calibration

    func captureForCalibration() {
        refreshPermissions()
        if !hasScreenPermission { TibiaCapturer.requestScreenRecordingPermission() }
        Task {
            do {
                calibrationFrame = try await frames.frame(maxAge: 0)
                calibrationMessage = ""
                analyzeCalibration()
            } catch {
                calibrationMessage = error.localizedDescription
            }
        }
    }

    /// Uses a saved screenshot (e.g. the client's own screenshots folder) instead of a live capture.
    func openCalibrationScreenshot() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.directoryURL = URL(fileURLWithPath: MapSource.defaultClientMinimapPath)
            .deletingLastPathComponent().appendingPathComponent("screenshots")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadCalibrationScreenshot(url)
    }

    func loadCalibrationScreenshot(_ url: URL) {
        guard let image = loadCGImage(url: url) else {
            calibrationMessage = "Não consegui abrir \(url.lastPathComponent)"
            return
        }
        // The client saves screenshots at 1 pixel per point.
        calibrationFrame = CapturedFrame(image: image, windowFrame: CGRect(x: 0, y: 0, width: image.width, height: image.height), scale: 1, pid: 0)
        analyzeCalibration()
    }

    /// Sets the minimap area from a rough selection (window points), snapped to the map's borders.
    func setMinimapSelection(_ rough: CGRect) {
        guard let frame = calibrationFrame else { return }
        if let snapped = MinimapReader.snapToMinimap(image: frame.image, around: frame.pixelRect(forPoints: rough), palette: store.palette) {
            let points = CGRect(x: snapped.minX / frame.scale, y: snapped.minY / frame.scale, width: snapped.width / frame.scale, height: snapped.height / frame.scale)
            config.minimapRect = points
            log("Minimapa encaixado em \(Int(points.minX)), \(Int(points.minY)), \(Int(points.width))×\(Int(points.height)) pt")
        } else {
            config.minimapRect = rough
            log("Não consegui encaixar a seleção nas bordas do minimapa; usando a seleção como está", isError: true)
        }
        analyzeCalibration()
    }

    func analyzeCalibration() {
        guard let frame = calibrationFrame else { return }
        guard config.minimapRect != nil else {
            calibrationMessage = "Arraste um retângulo sobre o minimapa"
            return
        }
        calibrationMessage = "Analisando…"
        Task {
            let (grid, result) = await bot.analyze(frame, config: config, near: status.position)
            calibrationGrid = grid
            calibrationResult = result
            if let grid {
                let where_ = result.map { "posição \($0.position) — \(Int($0.score * 100))% de acerto\($0.ambiguous ? " (ambígua)" : "")" } ?? "posição não encontrada"
                calibrationMessage = "Tile de \(String(format: "%.1f", grid.tileSize))px, grade \(grid.cols)×\(grid.rows), \(where_)"
                if let result {
                    bot.hint(result.position)
                    map.goTo(result.position, zoom: nil)
                }
            } else {
                calibrationMessage = "Não consegui ler o minimapa nessa área"
            }
        }
    }

    /// Saves what the bot sees (capture, minimap crop, readings of the minimap, of the HP and Mana
    /// bars and of the Targeting, permissions, log) to a folder for troubleshooting.
    func saveDiagnostics() {
        refreshPermissions()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let dir = Self.supportDirectory.appendingPathComponent("diagnostics/\(formatter.string(from: Date()))")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        Task {
            var lines = [
                "screenRecording: \(hasScreenPermission)",
                "accessibility: \(hasAccessibilityPermission)",
                "config: \(String(data: (try? JSONEncoder().encode(config)) ?? Data(), encoding: .utf8) ?? "")",
                "status: mode=\(String(describing: status.mode)) pos=\(status.position?.description ?? "nil") score=\(status.score) msg=\(status.message)",
                "lastClickTarget: \(status.clickTarget?.description ?? "nil")",
            ]
            do {
                let frame = try await frames.frame(maxAge: 0)
                lines.append("frame: image=\(frame.image.width)x\(frame.image.height) windowFrame=\(frame.windowFrame) scale=\(frame.scale) pid=\(frame.pid)")
                try? writePNG(frame.image, to: dir.appendingPathComponent("window.png"))
                for (name, rect) in [("minimap", config.minimapRect), ("game", config.gameRect)] {
                    guard let rect, let crop = frame.image.cropping(to: frame.pixelRect(forPoints: rect.insetBy(dx: -15, dy: -15)).integral) else { continue }
                    try? writePNG(crop, to: dir.appendingPathComponent("\(name)-com-margem-15pt.png"))
                }
                let (grid, result) = await bot.analyze(frame, config: config, near: status.position)
                if let grid {
                    lines.append("grid: tile=\(grid.tileSize)px \(grid.cols)x\(grid.rows) player=(\(grid.playerCol),\(grid.playerRow)) origin=\(grid.origin) known=\(grid.knownCount)")
                    if let image = store.palette.makeImage(indices: grid.tiles, width: grid.cols, height: grid.rows) {
                        try? writePNG(image, to: dir.appendingPathComponent("minimap-lido.png"))
                    }
                } else {
                    lines.append("grid: nil")
                }
                lines.append("locate: \(result.map { "\($0.position) score=\($0.score) n=\($0.compared) ambiguous=\($0.ambiguous)" } ?? "nil")")
                lines += await diagnoseVitals(frame, in: dir)
                lines += await diagnoseTargeting(frame, in: dir)
            } catch {
                lines.append("captureError: \(error.localizedDescription)")
            }
            lines.append("--- log")
            lines += logs.suffix(100).map { "\($0.date) \($0.text)" }
            try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("info.txt"), atomically: true, encoding: .utf8)
            log("Diagnóstico salvo em \(dir.path)")
            NSWorkspace.shared.activateFileViewerSelecting([dir])
        }
    }

    // MARK: - Waypoints

    func addWaypoint(at p: Position) {
        var wp = Waypoint(position: p, kind: newWaypointKind)
        if wp.kind == .useWith { wp.hotkey = "F1" }
        if let selection, let i = script.waypoints.firstIndex(where: { $0.id == selection }) {
            script.waypoints.insert(wp, at: i + 1)
        } else {
            script.waypoints.append(wp)
        }
        selection = wp.id
    }

    func moveWaypoint(_ id: UUID, to p: Position) {
        guard let i = script.waypoints.firstIndex(where: { $0.id == id }), script.waypoints[i].position != p else { return }
        script.waypoints[i].position = p
    }

    func deleteWaypoint(_ id: UUID) {
        guard let i = script.waypoints.firstIndex(where: { $0.id == id }) else { return }
        script.waypoints.remove(at: i)
        if selection == id {
            selection = script.waypoints.indices.contains(i) ? script.waypoints[i].id : script.waypoints.last?.id
        }
    }

    func setKind(_ kind: WaypointKind, for id: UUID) {
        guard let i = script.waypoints.firstIndex(where: { $0.id == id }) else { return }
        script.waypoints[i].kind = kind
        if kind == .useWith && script.waypoints[i].hotkey == nil { script.waypoints[i].hotkey = "F1" }
    }

    func select(_ id: UUID?) {
        selection = id
        if let id, let wp = script.waypoints.first(where: { $0.id == id }) {
            map.follow = false
            map.goTo(wp.position, zoom: nil)
        }
    }

    // MARK: - Files

    private func saveCurrentScript() {
        try? FileManager.default.createDirectory(at: Self.supportDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(script) {
            try? data.write(to: Self.supportDirectory.appendingPathComponent("current-script.json"))
        }
    }

    func newScript() {
        script = Script()
        scriptURL = nil
        scriptEdited = false
        selection = nil
    }

    func openScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = Self.supportDirectory.appendingPathComponent("scripts")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            script = try JSONDecoder().decode(Script.self, from: Data(contentsOf: url))
            scriptURL = url
            scriptEdited = false
            selection = nil
            if let first = script.waypoints.first { map.goTo(first.position, zoom: nil) }
        } catch {
            log("Erro ao abrir script: \(error.localizedDescription)", module: .cavebot, isError: true)
        }
    }

    func saveScript(as: Bool = false) {
        var url = scriptURL
        if url == nil || `as` {
            let dir = Self.supportDirectory.appendingPathComponent("scripts")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.directoryURL = dir
            panel.nameFieldStringValue = script.name + ".json"
            guard panel.runModal() == .OK else { return }
            url = panel.url
        }
        guard let url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(script).write(to: url)
            scriptURL = url
            scriptEdited = false
            log("Script salvo em \(url.lastPathComponent)", module: .cavebot)
        } catch {
            log("Erro ao salvar: \(error.localizedDescription)", module: .cavebot, isError: true)
        }
    }
}
