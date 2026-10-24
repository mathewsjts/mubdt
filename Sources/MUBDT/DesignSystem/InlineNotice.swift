import SwiftUI

/// A notice in the flow of a screen: what happened and what to do about it. Shown only while it
/// holds (permissions missing, bars not found, Tibia out of focus) or as a fixed hint (Chat Off).
struct InlineNotice<Actions: View>: View {
    let tone: Tone
    let symbol: String
    let title: String
    var message: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(tone.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                if let message {
                    Text(message).foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            Spacer(minLength: 0)
            actions
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(10)
        .background(tone.background, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(tone.color.opacity(0.3), lineWidth: 0.5))
    }
}

extension InlineNotice where Actions == EmptyView {
    init(tone: Tone, symbol: String, title: String, message: String? = nil) {
        self.init(tone: tone, symbol: symbol, title: title, message: message) { EmptyView() }
    }
}
