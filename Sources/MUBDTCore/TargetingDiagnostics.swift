import CoreGraphics
import Foundation

/// The Targeting part of "Salvar diagnóstico", to investigate wrong readings: the Battle List
/// (each entry), the Harmonia, the Área do jogo, the Criaturas and the Corpos com loot.
public enum TargetingDiagnostics {
    /// - Parameters:
    ///   - manualBattleList: the Battle List was read in an area selected by hand.
    ///   - manualHarmony: the Harmonia was read in an area selected by hand.
    public static func lines(_ readout: TargetingReadout, manualBattleList: Bool, manualHarmony: Bool) -> [String] {
        var lines: [String] = []
        let listSource = "source=\(manualBattleList ? "manual" : "auto")"
        if let list = readout.battleList {
            lines.append("battleList: \(list.entries.count) entradas \(listSource) area(px)=\(describe(list.area))")
            for (i, entry) in list.entries.enumerated() {
                lines.append("  \(i + 1). hp=\(Percent.text(entry.hp))\(entry.isAlvo ? " alvo" : "") rect=\(describe(entry.rect))")
            }
        } else {
            lines.append("battleList: nil (não encontrada) \(listSource)")
        }
        let harmonySource = "source=\(manualHarmony ? "manual" : "auto")"
        if let harmony = readout.harmony {
            lines.append("harmonia: \(harmony.harmony)/\(HarmonyReader.dots) \(harmonySource) area(px)=\(describe(harmony.area))")
        } else {
            lines.append("harmonia: nil (não encontrada) \(harmonySource)")
        }
        lines.append("gameArea(px): \(readout.gameArea.map(describe) ?? "nil")")
        if let creatures = readout.creatures {
            let list = creatures.creatures.isEmpty ? "nenhuma" : creatures.creatures.map(\.description).joined(separator: " ")
            lines.append("criaturas: \(list) alvo=\(creatures.target?.description ?? "nil")")
        } else {
            lines.append("criaturas: nil (sem Área do jogo)")
        }
        if let corpses = readout.corpses {
            lines.append("corpos: \(corpses.isEmpty ? "nenhum" : corpses.map(\.description).joined(separator: " "))")
        } else {
            lines.append("corpos: nil (sem Área do jogo)")
        }
        return lines
    }

    private static func describe(_ r: CGRect) -> String {
        "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))"
    }
}
