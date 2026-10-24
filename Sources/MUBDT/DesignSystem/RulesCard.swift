import SwiftUI
import MUBDTCore

/// A rule of an ordered list that presses a Hotkey (Regra de cura, Regra de ataque): what the
/// shared row needs to show its state.
protocol HotkeyRule: Identifiable where ID == UUID {
    var enabled: Bool { get set }
    var hotkey: String { get }
    var hasValidHotkey: Bool { get }
}

extension CureRule: HotkeyRule {}
extension AttackRule: HotkeyRule {}

/// One column of a rules list: "Abaixo de", 92 pt wide.
struct RuleColumn {
    let title: String
    let width: CGFloat
    var help: String?
}

/// Widths every rules list shares: the handle, the priority, "Ativa" and the trash.
enum RuleColumns {
    static let handle: CGFloat = 20
    static let priority: CGFloat = 34
    static let enabled: CGFloat = 36
    static let remove: CGFloat = 24
    static let spacing: CGFloat = 8
}

/// "Regras de cura" with "+ Adicionar regra", the column header, the rules (drag to reorder, the
/// one that just fired in green) and the Chat Off notice under the card. `fields` draws the
/// rule's own columns, in the order of `columns`.
struct RulesCard<Rule: HotkeyRule, Fields: View>: View {
    let title: String
    let subtitle: String
    let columns: [RuleColumn]
    @Binding var rules: [Rule]
    /// The empty list: "Nenhuma regra" with this symbol and text.
    let emptySymbol: String
    let emptyText: String
    let add: () -> Void
    let remove: (UUID) -> Void
    /// SwiftUI's `onMove` offsets; the new position is the new priority.
    let move: (IndexSet, Int) -> Void
    /// Whether the rule fired a moment ago ("● Disparou").
    let fired: (Rule) -> Bool
    @ViewBuilder let fields: (Binding<Rule>) -> Fields

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title, subtitle: subtitle) {
                Button(action: add) { Label("Adicionar regra", systemImage: "plus") }
            }
            VStack(spacing: 0) {
                RuleColumnsHeader(columns: columns)
                Divider()
                if rules.isEmpty {
                    ContentUnavailableView("Nenhuma regra", systemImage: emptySymbol, description: Text(emptyText))
                        .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(Array(rules.enumerated()), id: \.element.id) { i, rule in
                            let fired = fired(rule)
                            RuleRow(number: i + 1, rule: binding(for: rule), fired: fired, remove: { remove(rule.id) }, fields: fields)
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .listRowBackground(fired ? Color.green.opacity(0.08) : Color.clear)
                        }
                        .onMove(perform: move)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(minHeight: 160, maxHeight: .infinity)
            .card(padded: false)
            InlineNotice(tone: .notice, symbol: "exclamationmark.triangle.fill",
                         title: "Hotkeys numéricas só funcionam com o Chat Off.",
                         message: "Com o chat ligado, “1” vira texto no chat. " + HotkeyField.validKeysHelp)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Looks the rule up by id, so a row being removed never reads a stale index.
    private func binding(for rule: Rule) -> Binding<Rule> {
        Binding(
            get: { rules.first { $0.id == rule.id } ?? rule },
            set: { new in
                guard let i = rules.firstIndex(where: { $0.id == rule.id }) else { return }
                rules[i] = new
            }
        )
    }
}

/// "Prior.  Ativa  Recurso  Abaixo de …": the column titles over the rules.
struct RuleColumnsHeader: View {
    let columns: [RuleColumn]

    var body: some View {
        HStack(spacing: RuleColumns.spacing) {
            Color.clear.frame(width: RuleColumns.handle)
            Text("Prior.").frame(width: RuleColumns.priority, alignment: .leading)
            Text("Ativa").frame(width: RuleColumns.enabled, alignment: .leading)
            ForEach(columns, id: \.title) { column in
                Text(column.title)
                    .frame(width: column.width, alignment: .leading)
                    .help(column.help ?? "")
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: RuleColumns.remove)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 28)
    }
}
