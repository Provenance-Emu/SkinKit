import SwiftUI

/// Independent of the saved interface style. Missing preferences preserve
/// the original pause-only control replacements.
public enum ConsoleWidgetScope: String, CaseIterable, Sendable {
    case general, pause, app

    public static let defaultsKey = "SkinKit.consoleWidgetScope"
    public init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .pause
    }

    public var title: String {
        switch self {
        case .general: String(localized: "Colors only")
        case .pause: String(localized: "Pause menu widgets")
        case .app: String(localized: "All widgets")
        }
    }

    public var usesPauseWidgets: Bool { self != .general }
    public func appStyle(_ style: ConsoleStyle?) -> ConsoleStyle? {
        self == .app ? style : nil
    }
}

private struct AppConsoleKey: EnvironmentKey {
    static let defaultValue: ConsoleStyle? = nil
}

extension EnvironmentValues {
    /// Nil for Classic and for hosts that only want the palette and typography.
    public var appConsoleStyle: ConsoleStyle? {
        get { self[AppConsoleKey.self] }
        set { self[AppConsoleKey.self] = newValue }
    }
}

private struct AppConsoleScope: ViewModifier {
    let style: ConsoleStyle?
    @AppStorage(ConsoleWidgetScope.defaultsKey) private var scope = ConsoleWidgetScope.pause
    func body(content: Content) -> some View {
        content.consoleNavigationBars().environment(\.appConsoleStyle, scope.appStyle(style))
    }
}

public enum ConsoleWidgetRole: Sendable {
    case card, row, choice, readout
}

private struct AppConsoleFace: ViewModifier {
    let role: ConsoleWidgetRole
    @Environment(\.appConsoleStyle) private var style
    @Environment(\.isFocused) private var focused

    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            switch role {
            case .card:
                content.modifier(ConsoleLibraryFace(style: style, focused: focused))
            case .row:
                content.padding(.horizontal, 8).padding(.vertical, 4)
                    .consoleSettingsGroup(style)
            case .readout:
                content.monospacedDigit().fontDesign(style.type)
                    .foregroundStyle(style.ink)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(style.adaptive(4), in: RoundedRectangle(cornerRadius: style.desktopBevel ? 2 : 8))
                    .overlay { ConsoleRim(style: style, radius: 8) }
            case .choice:
                content.padding(.horizontal, 8).frame(minHeight: 44)
                    .foregroundStyle(style.ink)
                    .consoleKey(.secondary, style: style, focused: focused)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Install once at each host root. Changing scope leaves the navigation
    /// stack, active sheets and game session in place.
    public func consoleAppWidgets(_ style: ConsoleStyle?) -> some View {
        modifier(AppConsoleScope(style: style))
    }

    /// Use on the existing label or row, preserving its host action and binding.
    public func consoleWidget(_ role: ConsoleWidgetRole) -> some View {
        modifier(AppConsoleFace(role: role))
    }
}
