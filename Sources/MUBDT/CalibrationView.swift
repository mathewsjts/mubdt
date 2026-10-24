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
    }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button { state.captureForCalibration() } label: { Label("Capturar janela do Tibia", systemImage: "camera") }
                    Button("Abrir screenshot…") { state.openCalibrationScreenshot() }
                        .help("Testa a leitura com um screenshot salvo pelo cliente")
                    Button("Salvar diagnóstico") { state.saveDiagnostics() }
                        .help("Salva a captura, a leitura do minimapa e das barras de HP e Mana e o log numa pasta")
                    Spacer()
                    Toggle("Ao vivo", isOn: $state.liveCalibration)
                        .help("Atualiza a captura com os frames do Cavebot ou do Healer enquanto rodam")
                }
                Picker("Arrastar define", selection: $target) {
                    ForEach(Target.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Text("Capture a janela e arraste um retângulo sobre o minimapa — a seleção se encaixa sozinha nas bordas do mapa. Para waypoints de ação, selecione também a área do jogo. Se as barras de HP e Mana não forem encontradas, arraste sobre o interior de cada uma.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                screenshot
            }
            .padding(12)
            .frame(minWidth: 420)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    preview
                    rectEditor
                    barsSection
                    settings
                    mapSourceSection
                }
                .padding(12)
            }
            .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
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
                        selection(toView(r), color: .green, title: "Jogo")
                    }
                    vitalsOverlay(pixelsToView)
                    if let r = dragRect {
                        Rectangle().stroke(Color.yellow, lineWidth: 2)
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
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
                            }
                            dragRect = nil
                        }
                )
            }
        } else {
            ContentUnavailableView("Nenhuma captura", systemImage: "camera", description: Text("Abra o Tibia e clique em “Capturar janela do Tibia”."))
        }
    }

    private func selection(_ rect: CGRect, color: Color, title: String) -> some View {
        Rectangle()
            .stroke(color, lineWidth: 2)
            .background(color.opacity(0.12))
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .topLeading) {
                Text(title).font(.caption2.bold()).padding(2).background(color).foregroundStyle(.white).offset(y: -16)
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

    private var barsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Barras de HP e Mana").font(.headline)
            if state.config.vitalsAreas != nil {
                Text("Usando as áreas selecionadas à mão.")
                Button("Voltar à detecção automática") {
                    pendingBars = ManualBarsSelection()
                    state.clearManualBars()
                }
            } else {
                Text("Detecção automática.")
                Text("Se a leitura estiver errada, escolha “Barra de HP” ou “Barra de Mana” em “Arrastar define” e arraste sobre o interior da barra, sem a moldura.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Leitura").font(.headline)
            Text(state.calibrationMessage.isEmpty ? "—" : state.calibrationMessage)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if state.calibrationFrame != nil {
                Text(state.calibrationVitals?.summary ?? "Barras de HP e Mana não encontradas")
                    .font(.callout)
                    .monospacedDigit()
            }
            HStack(alignment: .top, spacing: 12) {
                if let grid = state.calibrationGrid {
                    VStack {
                        gridImage(grid.tiles, cols: grid.cols, rows: grid.rows, player: (grid.playerCol, grid.playerRow))
                        Text("Lido do minimapa").font(.caption)
                    }
                    if let result = state.calibrationResult, let floor = state.store.cached(result.position.z) {
                        VStack {
                            gridImage(mapPatch(floor, around: result.position, grid: grid), cols: grid.cols, rows: grid.rows, player: (grid.playerCol, grid.playerRow))
                            Text("Mapa na posição").font(.caption)
                        }
                    }
                }
            }
            if let frame = state.calibrationFrame, let rect = state.config.minimapRect,
               let crop = frame.image.cropping(to: frame.pixelRect(forPoints: rect.insetBy(dx: -6, dy: -6)).integral) {
                Image(decorative: crop, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 300)
                    .border(.secondary)
                Text("Captura ampliada (com 6pt de margem) — confira se a seleção cobre só o mapa.")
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
                    .frame(width: 150, height: 150 * CGFloat(rows) / CGFloat(cols))
                    .border(.secondary)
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

    // MARK: - Settings

    private var rectEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ajuste fino do minimapa (pontos)").font(.headline)
            if state.config.minimapRect != nil {
                rectStepper("x", \.origin.x)
                rectStepper("y", \.origin.y)
                rectStepper("largura", \.size.width)
                rectStepper("altura", \.size.height)
            } else {
                Text("Nenhuma área selecionada").foregroundStyle(.secondary)
            }
        }
    }

    private func rectStepper(_ title: String, _ keyPath: WritableKeyPath<CGRect, CGFloat>) -> some View {
        Stepper {
            Text(verbatim: "\(title): \(Int(state.config.minimapRect?[keyPath: keyPath] ?? 0))").monospacedDigit()
        } onIncrement: {
            state.config.minimapRect?[keyPath: keyPath] += 1
            state.analyzeCalibration()
        } onDecrement: {
            state.config.minimapRect?[keyPath: keyPath] -= 1
            state.analyzeCalibration()
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Configurações").font(.headline)
            Toggle("Detectar tamanho do sqm automaticamente", isOn: Binding(
                get: { state.config.tileSize == nil },
                set: { state.config.tileSize = $0 ? nil : (state.calibrationGrid?.tileSize ?? 2) }
            ))
            if let size = state.config.tileSize {
                Stepper("Pixels por sqm: \(size, specifier: "%.2f")", value: Binding(get: { size }, set: { state.config.tileSize = $0 }), in: 1...16, step: 0.25)
            }
            Stepper("Correção do personagem X: \(state.config.playerOffsetX)", value: $state.config.playerOffsetX, in: -5...5)
            Stepper("Correção do personagem Y: \(state.config.playerOffsetY)", value: $state.config.playerOffsetY, in: -5...5)
            Divider()
            Stepper("Intervalo de leitura: \(Int(state.config.tickInterval * 1000)) ms", value: $state.config.tickInterval, in: 0.05...1, step: 0.05)
            Stepper("Reclicar parado após: \(state.config.idleBeforeReclick, specifier: "%.1f")s", value: $state.config.idleBeforeReclick, in: 0.3...5, step: 0.1)
            Stepper("Pular waypoint preso após: \(Int(state.config.stuckTimeout))s", value: $state.config.stuckTimeout, in: 5...120, step: 5)
            Stepper("Margem da borda do minimapa: \(state.config.clickMargin) sqm", value: $state.config.clickMargin, in: 0...15)
            Toggle("Trazer o Tibia para frente antes de clicar", isOn: $state.config.activateTibia)
            Toggle("Devolver o cursor após clicar", isOn: $state.config.restoreCursor)
            Picker("Botão de “usar”", selection: $state.config.useButton) {
                ForEach(MouseButton.allCases, id: \.self) { Text($0.label).tag($0) }
            }
        }
    }

    private var mapSourceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Fonte do mapa").font(.headline)
            Picker("Fonte", selection: Binding(
                get: { if case .clientMinimap = state.mapSource { 1 } else { 0 } },
                set: { state.mapSource = $0 == 0 ? .tibiaMaps : .clientMinimap(path: MapSource.defaultClientMinimapPath) }
            )) {
                Text("tibiamaps.io (mapa completo)").tag(0)
                Text("Minimapa do seu cliente").tag(1)
            }
            .pickerStyle(.radioGroup)
            if case .clientMinimap(let path) = state.mapSource {
                Text(path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                Button("Escolher pasta…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.directoryURL = URL(fileURLWithPath: path)
                    if panel.runModal() == .OK, let url = panel.url { state.mapSource = .clientMinimap(path: url.path) }
                }
                Text("Use para servidores OT ou se quiser só as áreas que você explorou.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Baixar mapas novamente") { state.clearMapCache() }
            }
        }
    }
}
