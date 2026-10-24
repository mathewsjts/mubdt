import SwiftUI
import MUBDTCore

/// World map with floating panels for going to a coordinate, floors and zoom, like tibiamaps.io.
struct MapPanel: View {
    @ObservedObject var state: AppState
    @ObservedObject var map: MapController
    @State private var goToText = ""

    var body: some View {
        MapCanvas(state: state)
            .overlay(alignment: .topLeading) { goToPanel.padding(DS.Space.card) }
            .overlay(alignment: .topTrailing) { floorAndZoom.padding(DS.Space.card) }
            .overlay(alignment: .bottomLeading) { hoverPanel.padding(DS.Space.card) }
            .overlay(alignment: .bottomTrailing) { mapStatus.padding(DS.Space.card) }
            .onChange(of: map.floor) { _, z in state.loadFloor(z) }
    }

    private var goToPanel: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Ir para", text: $goToText, prompt: Text("Ir para: 32369,32241,7 ou link do tibiamaps"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .frame(maxWidth: 270)
                .onSubmit(goTo)
            Divider().frame(height: 18)
            Toggle(isOn: $map.follow) { Label("Seguir personagem", systemImage: "location.fill") }
                .toggleStyle(.button)
                .help("Centraliza o mapa no personagem")
        }
        .controlSize(.small)
        .floatingPanel(padding: 6)
    }

    private var floorAndZoom: some View {
        VStack(spacing: DS.Space.control) {
            VStack(spacing: 0) {
                mapButton("chevron.up", "Subir andar (,)") { map.changeFloor(-1) }
                Text(floorLabel)
                    .font(.callout.monospaced().weight(.semibold))
                Text("z \(map.floor)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                mapButton("chevron.down", "Descer andar (.)") { map.changeFloor(1) }
            }
            .floatingPanel(padding: DS.Space.tight)
            VStack(spacing: 0) {
                mapButton("plus", "Aproximar") { map.zoom(by: 1.5) }
                Divider().frame(width: 20)
                mapButton("minus", "Afastar") { map.zoom(by: 1 / 1.5) }
            }
            .floatingPanel(padding: DS.Space.tight)
        }
    }

    private func mapButton(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 32, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help)
    }

    @ViewBuilder
    private var hoverPanel: some View {
        if let hover = map.hover {
            HStack(spacing: 6) {
                Image(systemName: "plus.viewfinder").foregroundStyle(.secondary)
                Text(verbatim: hover.description)
            }
            .font(.caption.monospaced())
            .monospacedDigit()
            .padding(.horizontal, 4)
            .frame(height: 16)
            .floatingPanel(padding: DS.Space.tight)
        }
    }

    private var mapStatus: some View {
        HStack(spacing: 6) {
            if let loading = state.mapLoading {
                ProgressView().controlSize(.mini)
                Text(loading)
            } else {
                StatusDot(tone: .active, size: 6)
                Text("Mapa carregado · \(mapSourceName)")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
        .frame(height: 16)
        .floatingPanel(padding: DS.Space.tight)
    }

    private var mapSourceName: String {
        if case .clientMinimap = state.mapSource { return "minimapa do cliente" }
        return "tibiamaps"
    }

    private var floorLabel: String {
        let z = map.floor
        if z == 7 { return "0" }
        return z < 7 ? "+\(7 - z)" : "-\(z - 7)"
    }

    private func goTo() {
        guard let (p, zoom) = Position.parse(goToText) else { return }
        map.follow = false
        map.goTo(p, zoom: zoom.map { pow(2, CGFloat($0) + 1) })
    }
}
