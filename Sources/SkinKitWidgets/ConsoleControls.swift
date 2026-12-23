import SwiftUI

/// Keep the native Button (and its controller registration) in the host.
public struct ConsoleChoice: View {
    let style: ConsoleStyle
    let title: String
    let selected: Bool
    let disclosure: Bool

    public init(_ style: ConsoleStyle, _ title: String, selected: Bool = false, disclosure: Bool = false) {
        self.style = style
        self.title = title
        self.selected = selected
        self.disclosure = disclosure
    }

    public var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(.subheadline, design: style.type, weight: .semibold)).multilineTextAlignment(.center)
            if disclosure { Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true) }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 44, maxWidth: disclosure ? nil : .infinity, minHeight: 44)
        .consoleKey(selected ? .resume : .secondary, style: style)
        .overlay(alignment: .bottom) {
            if selected {
                Capsule().fill(style.strongInk(.resume))
                    .frame(width: 14, height: 3).padding(.bottom, 5)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A native menu preserves platform selection, focus, and dismissal.
public struct ConsolePicker<Value: Hashable, Options: View>: View {
    let style: ConsoleStyle
    let title: String
    let value: String
    @Binding var selection: Value
    let options: Options

    public init(_ style: ConsoleStyle, title: String, value: String, selection: Binding<Value>,
                @ViewBuilder options: () -> Options) {
        self.style = style
        self.title = title
        self.value = value
        _selection = selection
        self.options = options()
    }

    public var body: some View {
        Menu {
            Picker(title, selection: $selection) { options }
        } label: {
            ConsoleChoice(style, value, disclosure: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

#if !os(tvOS)
/// The native slider owns dragging, keyboard adjustment and VoiceOver.
public struct ConsoleSlider: View {
    let style: ConsoleStyle
    let title: String
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let step: Double
    let display: String

    public init(_ style: ConsoleStyle, title: String, value: Binding<Double>, in bounds: ClosedRange<Double>,
                step: Double, display: String) {
        self.style = style
        self.title = title
        self.bounds = bounds
        self.step = step
        _value = value
        self.display = display
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(.headline, design: style.type)).accessibilityHidden(true)
            HStack(spacing: 12) {
                Slider(value: $value, in: bounds, step: step)
                    .tint(style.accent)
                    .frame(minHeight: 44)
                    .accessibilityLabel(title)
                    .accessibilityValue(display)
                Text(display).monospacedDigit().font(.system(.subheadline, design: style.type, weight: .bold))
                    .fixedSize().accessibilityHidden(true)
            }
        }.foregroundStyle(style.ink)
    }
}
#endif

struct ConsoleKnob: View {
    let style: ConsoleStyle
    @Environment(\.accessibilityReduceTransparency) private var flat
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: flat || contrast == .increased ? [style.accent] :
                [.white, style == .bubble2000 ? .cyan : style.accent, .black.opacity(0.8)],
                center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: 16))
            .overlay { Circle().strokeBorder(.white.opacity(0.8)) }
            .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
            .frame(width: 19, height: 19)
            .allowsHitTesting(false)
    }
}
