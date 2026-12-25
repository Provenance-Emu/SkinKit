#if os(iOS) || os(tvOS)
import SkinKitBezels
import SwiftUI

/// Compact controls for the switcher or a host's own settings page.
public struct BezelProcessingControls: View {
    let status: BezelProcessingStatus
    @Binding var disabled: Set<BezelEffect>

    public init(status: BezelProcessingStatus, disabled: Binding<Set<BezelEffect>>) {
        self.status = status
        _disabled = disabled
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rendererName).font(.subheadline.bold())
                        if let preset = status.preset {
                            Text(preset).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                } icon: {
                    Image(systemName: "display")
                }
                .accessibilityElement(children: .combine)
                ForEach(BezelEffect.allCases.filter(status.supported.contains), id: \.self) { effect in
                    let enabled = !disabled.contains(effect)
                    let active = status.active.contains(effect)
                    Button {
                        if enabled { disabled.insert(effect) } else { disabled.remove(effect) }
                    } label: {
                        Label(title(effect), systemImage: enabled ? (active ? "checkmark.circle.fill" : "checkmark.circle") : "circle")
                            .font(.subheadline.weight(.medium))
                            .frame(minHeight: 44)
                            .padding(.horizontal, 12)
                            .background(.primary.opacity(enabled ? 0.13 : 0.05), in: Capsule())
                    }
                    #if os(iOS)
                    .buttonStyle(.plain)
                    #endif
                    .accessibilityValue(enabled ? (active ? Text("On") : Text("Enabled, inactive")) : Text("Off"))
                    .accessibilityIdentifier("bezels.effect." + effect.rawValue)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var rendererName: LocalizedStringKey {
        switch status.renderer {
        case .metal: "Metal"
        case .builtIn: "Built-in processing"
        case .none: "No processing"
        }
    }

    private func title(_ effect: BezelEffect) -> LocalizedStringKey {
        switch effect {
        case .reflections: "Reflections"
        case .screenEffects: "Screen effects"
        case .scanlines: "Scanlines"
        case .lcd: "LCD"
        case .blur: "Blur"
        case .bloom: "Bloom"
        }
    }
}
#endif
