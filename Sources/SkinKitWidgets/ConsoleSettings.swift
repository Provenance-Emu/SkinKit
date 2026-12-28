import SwiftUI

private struct SettingsStyleKey: EnvironmentKey {
    static let defaultValue: ConsoleStyle? = nil
}

private struct HostWidgetThemeKey: EnvironmentKey {
    static let defaultValue: WidgetTheme? = nil
}

extension EnvironmentValues {
    /// Only set on a themed pause destination. The library and Classic keep their own UI.
    public var consoleSettingsStyle: ConsoleStyle? {
        get { self[SettingsStyleKey.self] }
        set { self[SettingsStyleKey.self] = newValue }
    }
}

extension View {
    /// Scope widget styling to the pause destination. Native foreground and tint
    /// stay host-owned so Classic descendants retain the original colors.
    public func consoleSettings(_ style: ConsoleStyle?) -> some View {
        transformEnvironment(\.self) { values in
            if let style {
                if values.consoleSettingsStyle == nil {
                    values[HostWidgetThemeKey.self] = values.suppliedWidgetTheme
                }
                values.consoleSettingsStyle = style
                values.suppliedWidgetTheme = style.theme
            } else if values.consoleSettingsStyle != nil {
                values.consoleSettingsStyle = nil
                values.suppliedWidgetTheme = values[HostWidgetThemeKey.self]
                values[HostWidgetThemeKey.self] = nil
            }
        }
    }

    /// A translucent section with ruled edges over the console's continuous housing.
    public func consoleSettingsGroup(_ style: ConsoleStyle) -> some View {
        let edge = style.ink.opacity(0.19)
        return self.frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(style.ink)
            .background(style.adaptive(4).opacity(0.28))
            .overlay(alignment: .top) { Rectangle().fill(edge).frame(height: 1).allowsHitTesting(false) }
            .overlay(alignment: .bottom) { Rectangle().fill(edge).frame(height: 1).allowsHitTesting(false) }
    }

    /// Keep the host's List selection, swipe actions and scroll proxy intact.
    /// Apply .toggleStyle(.skinKit) to individual themed rows so Classic
    /// destinations pushed from this list retain the host's toggle style.
    @ViewBuilder public func consoleSettingsList(_ style: ConsoleStyle?) -> some View {
        if let style {
            self
                #if os(tvOS)
                // tvOS owns the List background. Leave a visible housing around it.
                .padding(24)
                #else
                .scrollContentBackground(.hidden)
                #endif
                .background { ConsoleHousing(style).ignoresSafeArea().allowsHitTesting(false) }
                .consoleSettings(style)
        } else {
            self.consoleSettings(nil)
        }
    }
}

/// A switch face for hosts that manage their own state or controller registration.
/// The enclosing control owns the action and accessibility value.
public struct ConsoleSwitchFace: View {
    private let style: ConsoleStyle
    private let isOn: Bool

    public init(_ style: ConsoleStyle, isOn: Bool) {
        self.style = style
        self.isOn = isOn
    }

    public var body: some View {
        HStack(spacing: 5) {
            if isOn { Text("On") }
            ConsoleKnob(style: style)
            if !isOn { Text("Off") }
        }
        .font(.system(.subheadline, design: style.type, weight: .bold))
        .padding(.horizontal, 12)
        .frame(minWidth: 72, minHeight: 44)
        .consoleKey(isOn ? .resume : .secondary, style: style)
        .accessibilityHidden(true)
    }
}

/// Inset search well. The caller retains its TextField, focus rules and query model.
public struct ConsoleSearchField<Field: View>: View {
    private let style: ConsoleStyle
    @Binding private var text: String
    private let field: Field

    public init(_ style: ConsoleStyle, text: Binding<String>, @ViewBuilder field: () -> Field) {
        self.style = style
        _text = text
        self.field = field()
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            field.textFieldStyle(.plain).frame(maxWidth: .infinity)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .foregroundStyle(style.ink)
        .padding(.leading, 14).padding(.trailing, text.isEmpty ? 14 : 2)
        .frame(minHeight: 44)
        .background { ConsoleSearchWell(style: style) }
    }
}

private struct ConsoleSearchWell: View {
    let style: ConsoleStyle
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.desktopBevel || style == .workbench ? 2 : 22, style: .continuous)
        shape.fill(style.adaptive(4))
            .overlay { shape.strokeBorder(.white.opacity(0.75), lineWidth: 2).offset(y: 1).clipShape(shape) }
            .overlay { shape.strokeBorder(style.accent.opacity(0.72)) }
            .overlay { shape.strokeBorder(.black.opacity(0.24), lineWidth: 3).blur(radius: 2).offset(y: 2).clipShape(shape) }
            .allowsHitTesting(false)
    }
}

extension View {
    /// Keep the library's existing field, filter menu, focus and clear behavior.
    public func consoleSearchSurface() -> some View {
        modifier(ConsoleSearchSurface())
    }
}

private struct ConsoleSearchSurface: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    func body(content: Content) -> some View {
        content.background {
            if let style { ConsoleSearchWell(style: style) }
        }
    }
}
