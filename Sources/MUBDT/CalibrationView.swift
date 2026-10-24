import SwiftUI
import MUBDTCore

struct CalibrationView: View {
    @ObservedObject var state: AppState
    @State private var target: Target = .minimap
    @State private var dragRect: CGRect?
    /// A bar dragged before the other one is known.
    @State private var pendingBars = ManualBarsSelection()

    enum Target: String, CaseIterable {
        case minimap = "Minimapa"
        case game = "Área do jogo (15×11 sqm)"
        case hpBar = "Barra de HP"
        case manaBar = "Barra de Mana"
        case battleList = "Battle List"
        case harmony = "Harmonia"

        /// The segment of "Arrastar define": short, so the six fit next to the inspector.
        var segment: String {
            switch self {
            case .game: "Área do jogo"
            case .hpBar: "HP"
            case .manaBar: "Mana"
            case .minimap, .battleList, .harmony: rawValue
            }
        }

        var hint: String {
            switch self {
            case .minimap: "Arraste um retângulo aproximado: a seleção se encaixa nas bordas do minimapa."
            case .game: "Selecione os 15×11 sqm da área do jogo, usados pelos waypoints de ação e pelo Targeting."
            case .hpBar, .manaBar: "Arraste sobre o interior da barra, sem a moldura."
            case .battleList: "Arraste em volta da janela da Battle List, do título até a última entrada."
            case .harmony: "Arraste em volta dos 5 pontos da Harmonia, ao lado da barra de experiência."
            }
        }

        var bar: VitalsBar? {
            switch self {
            case .hpBar: .hp
            case .manaBar: .mana
            case .minimap, .game, .battleList, .harmony: nil
            }
        }

        var targetingArea: TargetingArea? {
            switch self {
            case .battleList: .battleList
            case .harmony: .harmony
            case .minimap, .game, .hpBar, .manaBar: nil
            }
        }

        /// Areas stored in captured pixels; the others are in window points.
        var inPixels: Bool { bar != nil || targetingArea != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            controls
                .padding(.horizontal, DS.Space.content)
                .padding(.vertical, 10)
            Divider()
            screenshot
                .padding(DS.Space.content)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .inspector(isPresented: .constant(true)) {
            inspector
                .inspectorColumnWidth(min: 280, ideal: 320, max: 380)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: DS.Space.control) {
            HStack(spacing: DS.Space.control) {
                Button { state.captureForCalibration() } label: { Label("Capturar janela do Tibia", systemImage: "camera") }
                Button { state.openCalibrationScreenshot() } label: { Label("Abrir screenshot…", systemImage: "folder") }
                    .help("Testa a leitura com um screenshot salvo pelo cliente")
                Button { state.saveDiagnostics() } label: { Label("Salvar diagnóstico", systemImage: "square.and.arrow.down") }
                    .help("Salva a captura, as leituras do minimapa, das barras de HP e Mana e do Targeting e o log numa pasta")
                Spacer(minLength: 0)
                Toggle("Ao vivo", isOn: $state.liveCalibration)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("Atualiza a captura com os frames do Cavebot, do Healer ou do Targeting enquanto rodam")
            }
            Picker("Arrastar define", selection: $target) {
                ForEach(Target.allCases, id: \.self) { Text($0.segment).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text(target.hint)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Screenshot selection

    @ViewBuilder
    private var screenshot: some View {
        if let frame = state.calibrationFrame {
            GeometryReader { geo in
                let imageSize = CGSize(width: frame.image.width, height: frame.image.height)
                let k = min(geo.size.width / imageSize.width, geo.size.height / imageSize.height)
                // view point → window point
                let toPoints = { (p: CGPoint) in CGPoint(x: p.x / k / frame.scale, y: p.y / k / frame.scale) }
                let toView = { (r: CGRect) in CGRect(x: r.minX * frame.scale * k, y: r.minY * frame.scale * k, width: r.width * frame.scale * k, height: r.height * frame.scale * k) }
                // image pixel → view point
                let pixelsToView = { (r: CGRect) in CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k) }

                ZStack(alignment: .topLeading) {
                    Image(decorative: frame.image, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .frame(width: imageSize.width * k, height: imageSize.height * k)
                    if let r = state.config.minimapRect {
                        selection(toView(r), color: .blue, title: "Minimapa")
                    }
                    if let r = state.config.gameRect {
                        selection(toView(r), color: .green, title: "Jogo · 15×11 sqm")
                    }
                    vitalsOverlay(pixelsToView)
                    targetingOverlay(pixelsToView)
                    if let r = dragRect {
                        selection(r, color: .yellow, title: "Nova seleção", dashed: true)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 3)
                        .onChanged { g in
                            dragRect = CGRect(
                                x: min(g.startLocation.x, g.location.x), y: min(g.startLocation.y, g.location.y),
                                width: abs(g.location.x - g.startLocation.x), height: abs(g.location.y - g.startLocation.y)
                            )
                        }
                        .onEnded { _ in
                            guard let r = dragRect else { return }
                            let a = toPoints(CGPoint(x: r.minX, y: r.minY)), b = toPoints(CGPoint(x: r.maxX, y: r.maxY))
                            let rect = CGRect(x: a.x.rounded(), y: a.y.rounded(), width: (b.x - a.x).rounded(), height: (b.y - a.y).rounded())
                            switch target {
                            case .minimap: state.setMinimapSelection(rect)
                            case .game: state.config.gameRect = rect
                            case .hpBar: state.setBarSelection(.hp, rect, pending: &pendingBars)
                            case .manaBar: state.setBarSelection(.mana, rect, pending: &pendingBars)
                            case .battleList: state.setTargetingSelection(.battleList, rect)
                            case .harmony: state.setTargetingSelection(.harmony, rect)
                            }
                            dragRect = nil
                        }
                )
            }
        } else {
            ContentUnavailableView {
                Label("Nenhuma captura", systemImage: "viewfinder")
            } description: {
                Text("Abra o Tibia e clique em “Capturar janela do Tibia”, ou abra um screenshot salvo.")
            } actions: {
                HStack {
                    Button("Capturar janela do Tibia") { state.captureForCalibration() }
                        .buttonStyle(.borderedProminent)
                    Button("Abrir screenshot…") { state.openCalibrationScreenshot() }
                }
                .fixedSize()
            }
        }
    }

    /// An area over the capture: a 2 pt outline and its label above the top-left corner.
    private func selection(_ rect: CGRect, color: Color, title: String, dashed: Bool = false) -> some View {
        Rectangle()
            .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [6, 4] : []))
            .background(color.opacity(dashed ? 0.06 : 0.12))
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .topLeading) {
                HStack(spacing: DS.Space.tight) {
                    Rectangle().fill(color).frame(width: 7, height: 7)
                    Text(title)
                }
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 4))
                .fixedSize()
                .offset(y: -18)
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    // MARK: - HP and Mana bars

    /// The bars in use (manual or detected) and a bar dragged that still waits for the other one.
    @ViewBuilder
    private func vitalsOverlay(_ pixelsToView: @escaping (CGRect) -> CGRect) -> some View {
        let manual = state.config.vitalsAreas
        let suffix = manual == nil ? "" : " (manual)"
        if let areas = state.calibrationVitals?.areas ?? manual {
            selection(pixelsToView(areas.hp), color: .red, title: "HP" + suffix)
            selection(pixelsToView(areas.mana), color: .purple, title: "Mana" + suffix)
        }
        ForEach(VitalsBar.allCases, id: \.self) { bar in
            if let r = pendingBars.pending(bar) {
                selection(pixelsToView(r), color: .orange, title: "\(bar.label) (falta a outra barra)")
            }
        }
    }

    // MARK: - Targeting

    /// What the Targeting reads: the Battle List and its entries (the Alvo in red), the Harmonia,
    /// the Criaturas on their sqm (the Alvo's in red) and the Corpos com loot.
    @ViewBuilder
    private func targetingOverlay(_ pixelsToView: @escaping (CGRect) -> CGRect) -> some View {
        if let readout = state.calibrationTargeting {
            if let list = readout.battleList {
                let manual = state.config.targeting.battleListArea != nil
                selection(pixelsToView(list.area), color: .cyan,
                          title: "Battle List · \(Format.count(list.entries.count, "entrada", "entradas"))" + (manual ? " (manual)" : ""))
                ForEach(Array(list.entries.enumerated()), id: \.offset) { i, entry in
                    marker(pixelsToView(entry.rect), color: entry.isAlvo ? .red : .cyan,
                           label: entry.isAlvo ? "\(i + 1) Alvo" : "\(i + 1)")
                }
            }
            if let harmony = readout.harmony {
                let manual = state.config.targeting.harmonyArea != nil
                selection(pixelsToView(harmony.area), color: .orange,
                          title: "Harmonia \(harmony.harmony)/\(HarmonyReader.dots)" + (manual ? " (manual)" : ""))
            }
            if let creatures = readout.creatures {
                ForEach(creatures.creatures, id: \.self) { sqm in
                    if let r = readout.rect(of: sqm) {
                        let isAlvo = sqm == creatures.target
                        marker(pixelsToView(r.insetBy(dx: r.width * 0.08, dy: r.height * 0.08)),
                               color: isAlvo ? .red : .yellow, label: isAlvo ? "Alvo" : nil)
                    }
                }
            }
            ForEach(readout.corpses ?? [], id: \.self) { sqm in
                if let r = readout.rect(of: sqm) {
                    let v = pixelsToView(r.insetBy(dx: r.width * 0.15, dy: r.height * 0.15))
                    Circle()
                        .stroke(Color(red: 0.75, green: 0.9, blue: 1), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        .frame(width: v.width, height: v.height)
                        .offset(x: v.minX, y: v.minY)
                        .help("Corpo com loot em \(sqm.description)")
                }
            }
        }
    }

    /// A thin outline over something read (an entry, a Criatura), with an optional label inside.
    private func marker(_ rect: CGRect, color: Color, label: String?) -> some View {
        Rectangle()
            .stroke(color, lineWidth: 1.5)
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .topLeading) {
                if let label {
                    Text(label)
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 3)
                        .background(color.opacity(0.85))
                        .fixedSize()
                }
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    @ViewBuilder
    private var targetingSection: some View {
        let readout = state.calibrationTargeting
        LabeledContent {
            areaSource(.battleList)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Battle List")
                Text(readout?.battleList.map(listSummary) ?? "Não encontrada")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        LabeledContent {
            areaSource(.harmony)
        } label: {
            HStack(spacing: DS.Space.control) {
                Text("Harmonia")
                HarmonyDots(value: readout?.harmony?.harmony)
            }
        }
        LabeledContent("Criaturas") {
            Text(readout?.creatures.map(creatureSummary) ?? "Sem Área do jogo")
                .foregroundStyle(.secondary)
        }
        LabeledContent("Corpos com loot") {
            Text(readout?.corpses.map { "\($0.count)" } ?? "Sem Área do jogo")
                .foregroundStyle(.secondary)
        }
        let manual = [TargetingArea.battleList, .harmony].filter { state.manualArea($0) != nil }
        if manual.isEmpty {
            Text("Se a leitura estiver errada, escolha “Battle List” ou “Harmonia” em “Arrastar define” e arraste em volta dela.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            ForEach(manual, id: \.self) { area in
                Button("\(area.label): voltar ao automático") { state.clearManualArea(area) }
            }
        }
    }

    private func areaSource(_ area: TargetingArea) -> some View {
        Text(state.manualArea(area) == nil ? "Automática" : "Manual").foregroundStyle(.secondary)
    }

    /// "2 entradas · Alvo: 1 (45%)"
    private func listSummary(_ list: BattleListReading) -> String {
        var text = Format.count(list.entries.count, "entrada", "entradas")
        if let i = list.entries.firstIndex(where: \.isAlvo) {
            text += " · Alvo: \(i + 1) (\(Format.percent(list.entries[i].hp)))"
        }
        return text
    }

    /// "3 · Alvo em (1, 0)"
    private func creatureSummary(_ reading: CreatureReading) -> String {
        "\(reading.creatures.count)" + (reading.target.map { " · Alvo em \($0)" } ?? "")
    }

    // MARK: - Inspector

    private var inspector: some View {
        Form {
            Section("Leitura") { reading }
            Section("Ajuste fino — \(target.rawValue)") { rectEditor }
            Section("Barras") { bars }
            Section("Targeting") { targetingSection }
            Section {
                settings
            } header: {
                Label("Configurações", systemImage: "gearshape")
            }
            Section("Fonte do mapa") { mapSourceSection }
        }
        .formStyle(.grouped)
    }

    private var bars: some View {
        Group {
            let manual = state.config.vitalsAreas != nil
            ForEach(VitalsBar.allCases, id: \.self) { bar in
                LabeledContent {
                    Text(manual ? "Manual" : "Automática").foregroundStyle(.secondary)
                } label: {
                    HStack(spacing: DS.Space.control) {
                        Circle().fill(bar.color).frame(width: 7, height: 7)
                        Text(bar.label)
                        Text(Format.percent(state.calibrationVitals.map { $0[bar] }))
                            .font(.callout.monospaced())
                            .monospacedDigit()
                    }
                }
            }
            if manual {
                Button("Voltar ao automático") {
                    pendingBars = ManualBarsSelection()
                    state.clearManualBars()
                }
            } else {
                Text("Se a leitura estiver errada, escolha “HP” ou “Mana” em “Arrastar define” e arraste sobre o interior da barra.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Reading

    @ViewBuilder
    private var reading: some View {
        Text(state.calibrationMessage.isEmpty ? "—" : state.calibrationMessage)
            .font(.callout)
        if let grid = state.calibrationGrid {
            Grid(horizontalSpacing: DS.Space.card) {
                GridRow {
                    gridImage(grid.tiles, cols: grid.cols, rows: grid.rows, player: (grid.playerCol, grid.playerRow))
                    if let result = state.calibrationResult, let floor = state.store.cached(result.position.z) {
                        gridImage(mapPatch(floor, around: result.position, grid: grid), cols: grid.cols, rows: grid.rows, player: (grid.playerCol, grid.playerRow))
                    }
                }
                GridRow {
                    Text("Lido do minimapa")
                    if state.calibrationResult != nil { Text("Mapa na posição") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        if let frame = state.calibrationFrame, let rect = state.config.minimapRect,
           let crop = frame.image.cropping(to: frame.pixelRect(forPoints: rect.insetBy(dx: -6, dy: -6)).integral) {
            VStack(alignment: .leading, spacing: DS.Space.tight) {
                Image(decorative: crop, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 280)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
                Text("Captura ampliada, com 6 pt de margem: confira se a seleção cobre só o mapa.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func gridImage(_ tiles: [UInt8], cols: Int, rows: Int, player: (Int, Int)) -> some View {
        var tiles = tiles
        let p = player.1 * cols + player.0
        if tiles.indices.contains(p) { tiles[p] = unknownColor }
        let image = state.store.palette.makeImage(indices: tiles, width: cols, height: rows)
        return Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(CGFloat(cols) / CGFloat(rows), contentMode: .fit)
                    .frame(maxWidth: 130)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
            }
        }
    }

    private func mapPatch(_ floor: FloorMap, around p: Position, grid: MinimapGrid) -> [UInt8] {
        var out = [UInt8](repeating: unknownColor, count: grid.cols * grid.rows)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                out[r * grid.cols + c] = floor.color(x: p.x + c - grid.playerCol, y: p.y + r - grid.playerRow)
            }
        }
        return out
    }

    // MARK: - Ajuste fino

    /// The area of the target being dragged: window points for the minimap and the game view,
    /// capture pixels for the bars, the Battle List and the Harmonia (only when selected by hand).
    private var targetRect: Binding<CGRect?> {
        switch target {
        case .minimap: $state.config.minimapRect
        case .game: $state.config.gameRect
        case .hpBar, .manaBar:
            Binding(
                get: { target.bar.flatMap { state.config.vitalsAreas?[$0] } },
                set: { new in
                    guard let new, let bar = target.bar, var areas = state.config.vitalsAreas else { return }
                    if bar == .hp { areas.hp = new } else { areas.mana = new }
                    state.config.vitalsAreas = areas
                }
            )
        case .battleList: $state.config.targeting.battleListArea
        case .harmony: $state.config.targeting.harmonyArea
        }
    }

    @ViewBuilder
    private var rectEditor: some View {
        if targetRect.wrappedValue != nil {
            Grid(alignment: .leading, horizontalSpacing: DS.Space.control, verticalSpacing: DS.Space.control) {
                GridRow {
                    rectField("x", \.origin.x)
                    rectField("y", \.origin.y)
                }
                GridRow {
                    rectField("largura", \.size.width)
                    rectField("altura", \.size.height)
                }
            }
            Text(target.inPixels ? "Em pixels da captura." : "Em pontos da janela do Tibia.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text(emptyRectMessage)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var emptyRectMessage: String {
        if target.bar != nil { return "Barras na detecção automática. Arraste sobre uma barra para escolher à mão." }
        if let area = target.targetingArea { return "\(area.label) na detecção automática. Arraste em volta dela para escolher à mão." }
        return "Nenhuma área selecionada. Arraste sobre a captura."
    }

    private func rectField(_ title: String, _ keyPath: WritableKeyPath<CGRect, CGFloat>) -> some View {
        let value = Binding<Double>(
            get: { Double(targetRect.wrappedValue?[keyPath: keyPath] ?? 0) },
            set: { new in
                targetRect.wrappedValue?[keyPath: keyPath] = CGFloat(new.rounded())
                if target == .minimap { state.analyzeCalibration() }
            }
        )
        return HStack(spacing: DS.Space.tight) {
            Text(title).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .font(.callout.monospaced())
                .frame(width: 56)
            Stepper(title, value: value, step: 1)
                .labelsHidden()
        }
    }

    // MARK: - Settings

    @ViewBuilder
    private var settings: some View {
        Toggle("Detectar tamanho do sqm automaticamente", isOn: Binding(
            get: { state.config.tileSize == nil },
            set: { state.config.tileSize = $0 ? nil : (state.calibrationGrid?.tileSize ?? 2) }
        ))
        if let size = state.config.tileSize {
            stepperRow("Tamanho do sqm forçado", String(format: "%.2f px", size).replacingOccurrences(of: ".", with: ","),
                       value: Binding(get: { size }, set: { state.config.tileSize = $0 }), in: 1...16, step: 0.25)
        }
        stepperRow("Correção do personagem X", "\(state.config.playerOffsetX)",
                   value: intBinding(\.playerOffsetX), in: -5...5, step: 1)
        stepperRow("Correção do personagem Y", "\(state.config.playerOffsetY)",
                   value: intBinding(\.playerOffsetY), in: -5...5, step: 1)
        stepperRow("Intervalo de leitura", Format.milliseconds(state.config.tickInterval),
                   value: $state.config.tickInterval, in: 0.05...1, step: 0.05)
        Toggle("Trazer o Tibia para frente antes de clicar", isOn: $state.config.activateTibia)
        Toggle("Devolver o cursor após clicar", isOn: $state.config.restoreCursor)
        Picker("Botão de “usar”", selection: $state.config.useButton) {
            ForEach(MouseButton.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        stepperRow("Reclicar parado após", Format.seconds(state.config.idleBeforeReclick),
                   value: $state.config.idleBeforeReclick, in: 0.3...5, step: 0.1)
        stepperRow("Pular waypoint parado após", Format.seconds(state.config.stuckTimeout),
                   value: $state.config.stuckTimeout, in: 5...120, step: 5)
        stepperRow("Margem da borda do minimapa", "\(state.config.clickMargin) sqm",
                   value: intBinding(\.clickMargin), in: 0...15, step: 1)
    }

    private func stepperRow(_ title: String, _ shown: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) -> some View {
        LabeledContent(title) {
            HStack(spacing: DS.Space.tight) {
                Text(shown).monospacedDigit()
                Stepper(title, value: value, in: range, step: step)
                    .labelsHidden()
            }
        }
    }

    private func intBinding(_ keyPath: WritableKeyPath<BotConfig, Int>) -> Binding<Double> {
        Binding(get: { Double(state.config[keyPath: keyPath]) }, set: { state.config[keyPath: keyPath] = Int($0) })
    }

    @ViewBuilder
    private var mapSourceSection: some View {
        Picker("Fonte", selection: Binding(
            get: { if case .clientMinimap = state.mapSource { 1 } else { 0 } },
            set: { state.mapSource = $0 == 0 ? .tibiaMaps : .clientMinimap(path: MapSource.defaultClientMinimapPath) }
        )) {
            Text("tibiamaps (mapa completo)").tag(0)
            Text("Minimapa do seu cliente").tag(1)
        }
        if case .clientMinimap(let path) = state.mapSource {
            Text(path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            Button { chooseClientFolder(path) } label: { Label("Escolher pasta…", systemImage: "folder") }
            Text("Use para servidores OT ou se quiser só as áreas que você explorou.")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            Button("Baixar mapas novamente") { state.clearMapCache() }
        }
    }

    private func chooseClientFolder(_ path: String) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: path)
        if panel.runModal() == .OK, let url = panel.url { state.mapSource = .clientMinimap(path: url.path) }
    }
}
