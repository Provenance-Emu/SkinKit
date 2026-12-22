import SkinKit2Core
import SkinKitWidgetCore
import SwiftUI

/// Resolves symbolic colors only after state precedence. Never cache labels, focus or bindings.
struct Surface {
    var radius: CGFloat = 0
    var fill: Skin2Color
    var ink: Skin2Color
    var ring: Skin2Color?
    var width: CGFloat = 0
    var travel: CGFloat = 0
    var finish: Skin2MaterialName?
    var intensity = 0.0

    init(_ theme: WidgetTheme, role: WidgetRole, states: Set<WidgetState>, reduceMotion: Bool,
         reduceTransparency: Bool, increasedContrast: Bool) {
        let values = theme.document.resolve(role, states: states, reduceMotion: reduceMotion)
        fill = theme.color(.token(.surface))
        ink = theme.color(.token(.text))
        for property in values.values {
            apply(property, theme: theme, flat: reduceTransparency || increasedContrast)
        }

        // Composite translucent fills over a known opaque backing for predictable text contrast.
        let base = theme.color(.token(.surface))
        let opacity = fill.alpha
        fill = Skin2Color(red: fill.red * opacity + base.red * (1 - opacity),
                          green: fill.green * opacity + base.green * (1 - opacity),
                          blue: fill.blue * opacity + base.blue * (1 - opacity))
        let minimum = increasedContrast ? 7.0 : 4.5
        ink = ink.readable(on: fill, minimum: minimum)
        if ink.contrast(with: fill) < minimum {
            fill = fill.adjustedBacking(for: ink, minimum: minimum)
        }
        constrainFinish(minimum: minimum)
        if states.contains(.focused) {
            width = max(width, increasedContrast ? 4 : 3)
            ring = (ring ?? ink).readable(on: fill, minimum: 3)
        }
    }

    /// Bound the final, non-linear sRGB composite, including the highlight and bevel.
    /// A finish consists only of gray shades, so the two extremes bound every intermediate pixel.
    func finishBounds(at strength: Double) -> (dark: Skin2Color, light: Skin2Color) {
        let limits: (black: Double, white: Double)
        switch finish {
        case .crt: limits = (0.38, 0)
        case .gloss: limits = (0.14, 0.8)
        case .brushedMetal: limits = (0.11, 0.11)
        case .plasticGrain: limits = (0.11 + 0.55 * (1 - 0.11), 1)
        case nil: return (fill, fill)
        }
        func composite(_ shade: Double, _ alpha: Double) -> Skin2Color {
            let weight = alpha * strength
            func mix(_ channel: Double) -> Double { channel * (1 - weight) + shade * weight }
            return Skin2Color(red: mix(fill.red), green: mix(fill.green), blue: mix(fill.blue))
        }
        return (composite(0, limits.black), composite(1, limits.white))
    }

    private mutating func constrainFinish(minimum: Double) {
        guard finish != nil else { return }
        func passes(_ strength: Double) -> Bool {
            let bounds = finishBounds(at: strength)
            let lightInk = ink.luminance > fill.luminance
            let worst = lightInk ? bounds.light : bounds.dark
            return (ink.luminance > worst.luminance) == lightInk && worst.contrast(with: ink) >= minimum
        }
        guard !passes(intensity) else { return }
        // Find the strongest usable finish without crossing to the opposite side of the ink.
        var safe = 0.0
        var upper = intensity
        for _ in 0..<10 {
            let middle = (safe + upper) / 2
            if passes(middle) { safe = middle } else { upper = middle }
        }
        intensity = safe
    }

    private mutating func apply(_ property: WidgetProperty, theme: WidgetTheme, flat: Bool) {
        switch property {
        case .face(.roundedRect(let value)): radius = value
        case .face(.capsule): radius = .greatestFiniteMagnitude
        case .face(.rectangle): radius = 0
        case .fill(let value): fill = theme.color(value)
        case .ink(let value): ink = theme.color(value)
        case .offsetY(let value): travel = value
        case .ring(let color, let thickness):
            ring = theme.color(color)
            width = thickness
        case .material(let material, let strength):
            if !flat && strength > 0 {
                finish = material
                intensity = strength
            }
        }
    }
}

/// Cache small, color-independent texture tiles. SwiftUI draws the size-dependent rim and highlight.
private enum Grain {
    static let plastic = tile(lines: false)
    static let metal = tile(lines: true)

    static func tile(lines: Bool) -> CGImage? {
        let side = 64
        var seed: UInt32 = 81
        let pixels: [UInt8] = (0..<(side * side)).map { index in
            if !lines || index.isMultiple(of: side) { seed = seed &* 1664525 &+ 1013904223 }
            return UInt8(seed >> 24)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }
}

private struct Finish: View {
    let surface: Surface

    @ViewBuilder var body: some View {
        switch surface.finish {
        case .gloss:
            LinearGradient(stops: [
                .init(color: .white.opacity(0.8), location: 0),
                .init(color: .clear, location: 0.32),
                .init(color: .clear, location: 0.68),
                .init(color: .black.opacity(0.14), location: 0.87),
                .init(color: .white.opacity(0.42), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        case .plasticGrain, .brushedMetal:
            if let tile = surface.finish == .plasticGrain ? Grain.plastic : Grain.metal {
                Rectangle().fill(ImagePaint(image: Image(decorative: tile, scale: 2))).opacity(0.11)
            }
            if surface.finish == .plasticGrain {
                Rectangle().strokeBorder(
                    LinearGradient(colors: [.white, .white, .black.opacity(0.55), .black.opacity(0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            }
        case .crt:
            Canvas { context, size in
                for row in stride(from: 0.0, to: size.height, by: 3) {
                    context.fill(Path(CGRect(x: 0, y: row, width: size.width, height: 1)),
                                 with: .color(.black.opacity(0.38)))
                }
            }
        case nil: EmptyView()
        }
    }
}

extension WidgetTheme {
    public func resolved(for scheme: ColorScheme) -> Self {
        let overrides = scheme == .dark ? document.appearance?.dark : document.appearance?.light
        guard let overrides else { return self }
        var result = palette
        for (token, value) in overrides.colors { result[token] = Skin2Color(hex: value) }
        return Self(document: document, palette: result)
    }
}

extension WidgetFontDesign {
    var design: Font.Design {
        switch self {
        case .system: .default
        case .monospaced: .monospaced
        case .serif: .serif
        case .rounded: .rounded
        }
    }
}

struct WidgetDecoration: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.skinKitWidgetTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let role: WidgetRole
    let states: Set<WidgetState>

    func body(content: Content) -> some View {
        let active = states.union(focused ? [.focused] : []).union(enabled ? [] : [.disabled])
        let surface = Surface(theme.resolved(for: scheme), role: role, states: active, reduceMotion: reduceMotion,
                              reduceTransparency: reduceTransparency, increasedContrast: contrast == .increased)
        let shape = RoundedRectangle(cornerRadius: surface.radius, style: .circular)
        return content
            .fontDesign(theme.document.appearance?.font?.design)
            .foregroundStyle(surface.ink.swiftUI)
            .background {
                ZStack {
                    surface.fill.swiftUI
                    Finish(surface: surface).compositingGroup().opacity(surface.intensity)
                }.clipShape(shape).allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay {
                if let ring = surface.ring {
                    shape.strokeBorder(ring.swiftUI, lineWidth: surface.width)
                        .overlay {
                            if active.contains(.focused) {
                                shape.inset(by: surface.width).strokeBorder(surface.fill.swiftUI, lineWidth: 1)
                            }
                        }
                        .shadow(color: surface.finish == .crt ? ring.swiftUI.opacity(0.55) : .clear, radius: 4)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .offset(y: surface.travel)
    }
}

extension View {
    /// Style existing native controls or a panel without changing layout, identity, or gestures.
    public func skinKitSurface(_ role: WidgetRole, states: Set<WidgetState> = []) -> some View {
        modifier(WidgetDecoration(role: role, states: states))
    }
}

public struct SkinKitButtonStyle: ButtonStyle {
    let role: WidgetRole
    let isFocused: Bool
    let selected: Bool

    public func makeBody(configuration: Configuration) -> some View {
        var states = Set<WidgetState>()
        if isFocused { states.insert(.focused) }
        if selected { states.insert(.selected) }
        if configuration.isPressed { states.insert(.pressed) }
        return configuration.label
            .skinKitSurface(role, states: states)
            .contentShape(Rectangle())
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension ButtonStyle where Self == SkinKitButtonStyle {
    /// Hosts supply padding and hit geometry, including existing pause tile sizing.
    public static func skinKit(_ role: WidgetRole, isFocused: Bool = false, selected: Bool = false) -> Self {
        Self(role: role, isFocused: isFocused, selected: selected)
    }
}

/// Use the host's binding and a native accessibility representation.
public struct SkinKitToggleStyle: ToggleStyle {
    @Environment(\.skinKitWidgetTheme) private var theme
    @ViewBuilder public func makeBody(configuration: Configuration) -> some View {
        if let style = ConsoleStyle(theme) {
            toggle(configuration).buttonStyle(.plain)
                .foregroundStyle(style.ink)
                .overlay(alignment: .bottom) { Divider() }
        } else {
            toggle(configuration).buttonStyle(.skinKit(.secondaryButton, selected: configuration.isOn))
        }
    }

    private func toggle(_ configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Spacer()
                if let style = ConsoleStyle(theme) {
                    HStack(spacing: 5) {
                        if configuration.isOn { Text("On") }
                        Circle().fill(style.accent.gradient)
                            .overlay(Circle().strokeBorder(.white.opacity(0.7)))
                            .shadow(radius: 1, y: 1).frame(width: 17, height: 17)
                        if !configuration.isOn { Text("Off") }
                    }
                    .font(.system(.subheadline, design: style.type, weight: .bold))
                    .padding(.horizontal, 10).frame(minHeight: 34)
                    .consoleKey(configuration.isOn ? .resume : .secondary, style: style)
                    .accessibilityHidden(true)
                } else {
                    Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                        .accessibilityHidden(true)
                }
            }.padding(.horizontal, ConsoleStyle(theme) == nil ? 16 : 2)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.automatic)
        }
    }
}

extension ToggleStyle where Self == SkinKitToggleStyle {
    public static var skinKit: Self { Self() }
}
