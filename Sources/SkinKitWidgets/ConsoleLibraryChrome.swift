import SwiftUI

/// Dock and button decoration only. The host retains its scroll reader, keyboard
/// focus, content shapes, menu actions and native appearance in the other scopes.
extension View {
    @ViewBuilder public func consoleDock<Native: View>(
        _ style: ConsoleStyle?, @ViewBuilder native: (Self) -> Native
    ) -> some View {
        if let style {
            let square = style.desktopBevel || style == .workbench
            let panel = RoundedRectangle(cornerRadius: square ? 2 : 24, style: .continuous)
            self.background {
                panel.fill(style.adaptive(2))
                    .overlay {
                        panel.fill(LinearGradient(colors: [style.adaptive(4).opacity(0.75), style.adaptive(3)],
                                                  startPoint: .top, endPoint: .bottom))
                    }
                    .allowsHitTesting(false)
            }
            .clipShape(panel)
            .overlay { ConsoleRim(style: style, radius: 24) }
            .shadow(color: .black.opacity(0.24), radius: square ? 1 : 5, y: 3)
        } else { native(self) }
    }

    @ViewBuilder public func consoleDockItem<Native: View>(
        _ style: ConsoleStyle?, selected: Bool, @ViewBuilder native: (Self) -> Native
    ) -> some View {
        if let style {
            self.fontDesign(style.type)
                .frame(minWidth: 44, minHeight: 36)
                .consoleKey(.tab, style: style, selected: selected)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityAddTraits(selected ? .isSelected : [])
        } else { native(self) }
    }

    /// A shallow, opaque bar for custom navigation headers outside UIKit.
    public func consoleNavigationSurface() -> some View {
        modifier(ConsoleNavigationSurface())
    }

    /// Reserve the same two baselines for short titles, but let longer names
    /// wrap to their natural height, including at accessibility text sizes.
    public func consoleGameTitle() -> some View {
        self.lineLimit(2...)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ConsoleNavigationSurface: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            content.fontDesign(style.type)
                .background {
                    let colors = style.usesWindowToolbar ? style.titleBarColors.map(style.hex) :
                        [style.adaptive(4), style.adaptive(2), style.adaptive(3)]
                    LinearGradient(colors: colors, startPoint: style == .win98 ? .leading : .top,
                                   endPoint: style == .win98 ? .trailing : .bottom)
                        .ignoresSafeArea(edges: .top).allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(style.accent.opacity(0.55)).frame(height: 1)
                        .shadow(color: .white.opacity(0.6), radius: 0, y: 1).allowsHitTesting(false)
                }
        } else { content }
    }
}
