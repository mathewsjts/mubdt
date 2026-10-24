import SwiftUI

/// Top of a module screen: icon, title, status, what the module reads (meters) and its on/off.
struct ModuleHeader<Meters: View>: View {
    let module: Module
    let status: ModuleStatus
    @Binding var isOn: Bool
    /// "⌃⌥H · abre desligado"
    var caption: String?
    @ViewBuilder var meters: Meters

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: module.symbol)
                .font(.title2)
                .foregroundStyle(isOn ? status.tone.text : .secondary)
                .frame(width: 40, height: 40)
                .background(isOn ? status.tone.background : DS.Palette.fill, in: RoundedRectangle(cornerRadius: DS.Radius.panel))
            VStack(alignment: .leading, spacing: DS.Space.tight) {
                Text(module.title).font(.title.bold())
                StatusCapsule(status: status)
            }
            .frame(minWidth: 140, idealWidth: 210, maxWidth: 210, alignment: .leading)
            meters
                .frame(maxWidth: 560)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: DS.Space.tight) {
                Toggle(module.title, isOn: $isOn)
                    .toggleStyle(.switch)
                    .controlSize(.large)
                    .labelsHidden()
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, DS.Space.module)
        .padding(.vertical, 18)
        .background(DS.Palette.content)
        .overlay(alignment: .bottom) { Divider() }
    }
}

extension ModuleHeader where Meters == EmptyView {
    init(module: Module, status: ModuleStatus, isOn: Binding<Bool>, caption: String? = nil) {
        self.init(module: module, status: status, isOn: isOn, caption: caption) { EmptyView() }
    }
}

/// "Regras de cura" with its description and an action on the right.
struct SectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Space.card) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.bold())
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}
