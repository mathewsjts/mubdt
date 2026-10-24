import SwiftUI

/// Every message of the Cavebot, the Healer and the app, filtered by module, newest at the bottom.
struct LogView: View {
    @ObservedObject var state: AppState
    /// nil: all modules.
    @State private var filter: LogModule?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Filtro", selection: $filter) {
                    Text("Todos").tag(LogModule?.none)
                    ForEach(LogModule.allCases, id: \.self) { Text($0.rawValue).tag(LogModule?.some($0)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Text("Rolagem automática ativa")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button { state.logs.removeAll() } label: { Label("Limpar", systemImage: "trash") }
            }
            .padding(.horizontal, DS.Space.content)
            .padding(.vertical, 10)
            Divider()
            lines
        }
        .background(DS.Palette.content)
    }

    private var lines: some View {
        let shown = filter.map { module in state.logs.filter { $0.module == module } } ?? state.logs
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { line in
                        LogRow(line: line, isLast: line.id == shown.last?.id)
                            .id(line.id)
                    }
                }
                .padding(.vertical, DS.Space.control)
            }
            .overlay {
                if shown.isEmpty {
                    ContentUnavailableView("Nada no Log", systemImage: "list.bullet.rectangle")
                }
            }
            .onChange(of: shown.last?.id) { _, last in
                if let last { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }
}

/// "00:42:18  Healer  HP 64% · Regra 3 · F2 · Cura"
struct LogRow: View {
    let line: LogLine
    var isLast = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(Format.time.string(from: line.date))
                .foregroundStyle(.secondary)
            Text(line.module.rawValue)
                .fontWeight(.semibold)
                .foregroundStyle(line.module.color)
                .frame(width: 64, alignment: .leading)
            Text(line.text)
                .foregroundStyle(line.isError ? DS.Palette.failText : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout.monospaced())
        .textSelection(.enabled)
        .padding(.horizontal, DS.Space.content)
        .padding(.vertical, 2)
        .background(isLast ? Color.accentColor.opacity(0.12) : .clear)
    }
}

extension LogModule {
    var color: Color {
        switch self {
        case .cavebot: DS.Palette.accentText
        case .healer: DS.Palette.okText
        case .targeting: DS.Palette.warnText
        case .system: .secondary
        }
    }
}
