import SwiftUI
import MUBDTCore

/// World map with floor/zoom controls, like tibiamaps.io.
struct MapPanel: View {
    @ObservedObject var state: AppState
    @ObservedObject var map: MapController
    @State private var goToText = ""

    var body: some View {
        ZStack {
            MapCanvas(state: state)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    TextField("Ir para: 32369,32241,7 ou link do tibiamaps", text: $goToText)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 320)
                        .onSubmit(goTo)
                    Spacer()
                    Toggle(isOn: $map.follow) { Label("Seguir personagem", systemImage: "location.fill") }
                        .toggleStyle(.button)
                        .help("Centraliza o mapa no personagem")
                }
                .padding(10)

                Spacer()

                HStack(alignment: .bottom) {
                    if let hover = map.hover {
                        Text("\(hover.x), \(hover.y), \(hover.z)")
                            .font(.system(.body, design: .monospaced))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
                    if let loading = state.mapLoading {
                        Text(loading)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer()
                    controls
                }
                .padding(10)
            }
        }
        .onChange(of: map.floor) { _, z in state.loadFloor(z) }
    }

    private var controls: some View {
        VStack(spacing: 6) {
            Button { map.changeFloor(-1) } label: { Image(systemName: "chevron.up") }
                .help("Subir andar (,)")
            Text(floorLabel)
                .font(.system(.caption, design: .monospaced).bold())
                .frame(width: 44)
            Button { map.changeFloor(1) } label: { Image(systemName: "chevron.down") }
                .help("Descer andar (.)")
            Divider().frame(width: 30)
            Button { map.zoom(by: 1.5) } label: { Image(systemName: "plus") }
            Button { map.zoom(by: 1 / 1.5) } label: { Image(systemName: "minus") }
        }
        .buttonStyle(.bordered)
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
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
