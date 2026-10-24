import SwiftUI

/// "Últimas ações": what a module did, newest first, or `emptyText` ("Nenhuma ação ainda").
/// Each item is a `RecentActionRow`.
struct RecentActionsCard<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let emptyText: String
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Últimas ações").font(.headline)
            if items.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in row(item) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

/// "12:04:31  Regra 2        [⌨ 3]  Cura": when, what, the key pressed and a short detail.
struct RecentActionRow: View {
    let date: Date
    let title: String
    var key: String?
    /// After the key, in a narrow column ("Cura", "Poção").
    var detail: String?

    var body: some View {
        HStack(spacing: DS.Space.control) {
            Text(Format.time.string(from: date))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let key { CodeChip(text: key) }
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
        }
        .font(.callout)
        .frame(height: 26)
        .overlay(alignment: .bottom) { Divider() }
    }
}
