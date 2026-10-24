import CoreGraphics
import Foundation
import MUBDTCore

// Offline tool to test minimap reading against a screenshot of the Tibia client.
//   mubdt-cli locate <screenshot.png> <x> <y> <w> <h> [--snap] [--client] [--floor z]
//   mubdt-cli path <x,y,z> <x,y,z> [--client]
//   mubdt-cli vitals <screenshot.png> [<x> <y> <w> <h> do HP <x> <y> <w> <h> da Mana]
//   mubdt-cli targeting <screenshot.png> [--battle-list x,y,w,h] [--harmonia x,y,w,h] [--game x,y,w,h]

let args = Array(CommandLine.arguments.dropFirst())
let useClient = args.contains("--client")
let cache = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MUBDT/maps")
let store = MapStore(source: useClient ? .clientMinimap(path: MapSource.defaultClientMinimapPath) : .tibiaMaps, cacheDirectory: cache)

func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func run() async throws {
    switch args.first {
    case "locate":
        guard args.count >= 6, let image = loadCGImage(url: URL(fileURLWithPath: args[1])),
              let x = Double(args[2]), let y = Double(args[3]), let w = Double(args[4]), let h = Double(args[5])
        else { print("uso: locate <img> <x> <y> <w> <h>"); return }

        let floors = option("--floor").flatMap(Int.init).map { [$0] } ?? Array(0...15)
        var maps: [FloorMap] = []
        let t0 = Date()
        for z in floors { maps.append(try await store.floor(z)) }
        print("mapas carregados em \(String(format: "%.2f", Date().timeIntervalSince(t0)))s, paleta com \(store.palette.colors.count) cores")

        var crop = CGRect(x: x, y: y, width: w, height: h)
        if args.contains("--snap"), let snapped = MinimapReader.snapToMinimap(image: image, around: crop, palette: store.palette) {
            print("seleção encaixada: \(snapped)")
            crop = snapped
        }
        guard let grid = MinimapReader.read(image: image, crop: crop, palette: store.palette) else {
            print("falha ao ler minimapa"); return
        }
        print("tile=\(grid.tileSize)px grid=\(grid.cols)x\(grid.rows) jogador=(\(grid.playerCol),\(grid.playerRow)) conhecidos=\(grid.knownCount)")
        for r in 0..<grid.rows {
            var line = ""
            for c in 0..<grid.cols {
                let t = grid.tile(c, r)
                if c == grid.playerCol && r == grid.playerRow {
                    line += "@"
                } else if t == unknownColor {
                    line += "."
                } else {
                    line += String(UnicodeScalar(UInt8(97 + Int(t) % 26)))
                }
            }
            print(line)
        }

        let localizer = Localizer()
        for map in maps {
            let t = Date()
            if let result = localizer.locateAnywhere(grid, floor: map) {
                print("andar \(map.z): \(result.position) score=\(String(format: "%.3f", result.score)) n=\(result.compared) ambiguo=\(result.ambiguous) (\(String(format: "%.2f", Date().timeIntervalSince(t)))s)")
                if let near = localizer.locateNear(grid, around: result.position.offset(dx: 3, dy: -2), radius: 8, floor: map) {
                    print("  busca local a partir de +3,-2: \(near.position) score=\(String(format: "%.3f", near.score))")
                }
            } else {
                print("andar \(map.z): nada (\(String(format: "%.2f", Date().timeIntervalSince(t)))s)")
            }
        }

    case "path":
        guard args.count >= 3, let a = Position.parse(args[1])?.position, let b = Position.parse(args[2])?.position else {
            print("uso: path <x,y,z> <x,y,z>"); return
        }
        let map = try await store.floor(a.z)
        let t = Date()
        switch Pathfinder.search(on: map, from: a, to: b) {
        case let .found(path):
            print("\(path.count) passos em \(String(format: "%.3f", Date().timeIntervalSince(t)))s")
            print(path.map(\.description).joined(separator: " -> "))
        case .noPath:
            print("sem caminho")
        case .unknown:
            print("sem resposta: ponto fora do mapa ou distantes demais")
        }

    case "vitals":
        guard args.count >= 2, let image = loadCGImage(url: URL(fileURLWithPath: args[1])) else {
            print("uso: vitals <img> [<x> <y> <w> <h> do HP <x> <y> <w> <h> da Mana]"); return
        }
        var areas: VitalsAreas?
        if args.count >= 10 {
            let n = args[2...9].compactMap(Double.init)
            guard n.count == 8 else { print("áreas inválidas"); return }
            areas = VitalsAreas(hp: CGRect(x: n[0], y: n[1], width: n[2], height: n[3]), mana: CGRect(x: n[4], y: n[5], width: n[6], height: n[7]))
        }
        let t = Date()
        guard let reading = VitalsReader.read(image: image, areas: areas) else {
            print("barras não encontradas"); return
        }
        print("HP \(Percent.text(reading.hp)) área=\(reading.areas.hp)")
        print("Mana \(Percent.text(reading.mana)) área=\(reading.areas.mana)")
        print("(\(String(format: "%.3f", Date().timeIntervalSince(t)))s)")

    case "targeting":
        guard args.count >= 2, let image = loadCGImage(url: URL(fileURLWithPath: args[1])) else {
            print("uso: targeting <img> [--battle-list x,y,w,h] [--harmonia x,y,w,h] [--game x,y,w,h]"); return
        }
        var gameArea: CGRect?
        if let text = option("--game") {
            let n = text.split(separator: ",").compactMap { Double($0) }
            guard n.count == 4 else { print("Área do jogo inválida"); return }
            gameArea = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        var harmonyArea: CGRect?
        if let text = option("--harmonia") {
            let n = text.split(separator: ",").compactMap { Double($0) }
            guard n.count == 4 else { print("área da Harmonia inválida"); return }
            harmonyArea = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        var battleListArea: CGRect?
        if let text = option("--battle-list") {
            let n = text.split(separator: ",").compactMap { Double($0) }
            guard n.count == 4 else { print("área da Battle List inválida"); return }
            battleListArea = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        let t = Date()
        printBattleList(image: image, area: battleListArea)
        if let harmony = HarmonyReader.read(image: image, area: harmonyArea) {
            print("Harmonia \(harmony.harmony)/\(HarmonyReader.dots) área=\(harmony.area)")
        } else {
            print("Harmonia não encontrada")
        }
        printGameArea(image: image, area: gameArea)
        print("(\(String(format: "%.3f", Date().timeIntervalSince(t)))s)")

    default:
        print("comandos: locate, path, vitals, targeting")
    }
}

/// The Battle List entries, top first: HP, Alvo and where to click.
func printBattleList(image: CGImage, area: CGRect?) {
    guard let reading = BattleListReader.read(image: image, area: area) else {
        print("Battle List não encontrada"); return
    }
    print("Battle List: \(reading.entries.count) entradas área=\(reading.area)")
    for (i, entry) in reading.entries.enumerated() {
        print("  \(i + 1). HP \(Percent.text(entry.hp))\(entry.isAlvo ? " Alvo" : "") clique=\(entry.rect)")
    }
}

/// Criaturas, Alvo and Corpos com loot in the Área do jogo, by sqm relative to the character
/// (x to the east, y to the south).
func printGameArea(image: CGImage, area: CGRect?) {
    guard let area else {
        print("Área do jogo: passe --game x,y,w,h (pixels da captura) para ler Criaturas e corpos"); return
    }
    guard let creatures = CreatureReader.read(image: image, gameArea: area),
          let corpses = CorpseReader.read(image: image, gameArea: area)
    else {
        print("Área do jogo fora da imagem"); return
    }
    print("Criaturas: \(creatures.creatures.count) \(creatures.creatures.map(\.description).joined(separator: " "))")
    print("Alvo: \(creatures.target?.description ?? "nenhum")")
    print("Corpos com loot: \(corpses.count) \(corpses.map(\.description).joined(separator: " "))")
}

let done = DispatchSemaphore(value: 0)
Task {
    do { try await run() } catch { print("erro: \(error.localizedDescription)") }
    done.signal()
}
done.wait()
