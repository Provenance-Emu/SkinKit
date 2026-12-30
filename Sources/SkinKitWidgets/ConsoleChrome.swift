import SwiftUI

private struct ConsoleNavigationFace: ViewModifier {
    let selected: Bool
    @Environment(\.appConsoleStyle) private var style
    @Environment(\.isFocused) private var focused

    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            content.frame(minHeight: 44)
                .consoleKey(.tab, style: style, selected: selected, focused: focused)
                .contentShape(Rectangle())
                .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            content
        }
    }
}

private struct ConsolePanelFace: ViewModifier {
    @Environment(\.appConsoleStyle) private var style

    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            content.fontDesign(style.type).foregroundStyle(style.ink)
                .background { ConsoleHousing(style).allowsHitTesting(false) }
                .clipShape(RoundedRectangle(cornerRadius: style.desktopBevel ? 3 : 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: style.desktopBevel ? 3 : 18, style: .continuous)
                        .strokeBorder(style.ink.opacity(0.25)).allowsHitTesting(false)
                }
        } else {
            content
        }
    }
}

extension View {
    /// Apply to the existing navigation label so its host keeps routing, focus and shortcuts.
    public func consoleNavigationKey(selected: Bool) -> some View {
        modifier(ConsoleNavigationFace(selected: selected))
    }

    /// Only the app-owned panel uses this material. Its presenter owns dismissal and modality.
    public func consoleDialogPanel() -> some View { modifier(ConsolePanelFace()) }
}

#if os(iOS)
import UIKit

/// A bar can be shared by multiple visible hosts (for example a split view).
/// Restore the host's appearances after the last interested view leaves.
@MainActor
final class BarTheme {
    private static let themes = NSMapTable<UIView, BarTheme>.weakToStrongObjects()
    private var owners: [(id: ObjectIdentifier, style: ConsoleStyle)] = []
    private var sizeRegistration: (any UITraitChangeRegistration)?
    private let restore: () -> Void
    private let apply: (ConsoleStyle) -> Void
    private var current: ConsoleStyle?

    /// Stretch the finish across the navigation bar, including its scroll edge
    /// and safe-area extension. UIKit continues to position and animate items.
    private static func titleBarImage(_ style: ConsoleStyle) -> UIImage? {
        guard style.usesWindowToolbar else { return nil }
        let colors = style.titleBarColors.map { UIColor(style.hex($0)).cgColor }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors as CFArray, locations: nil) else { return nil }
        let size = CGSize(width: 64, height: 64)
        return UIGraphicsImageRenderer(size: size).image { context in
            let end = style == .win98 ? CGPoint(x: size.width, y: 0) : CGPoint(x: 0, y: size.height)
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: end, options: [])
        }.resizableImage(withCapInsets: .zero, resizingMode: .stretch)
    }

    private init(_ bar: UIView) {
        let tint = bar.tintColor
        if let nav = bar as? UINavigationBar {
            let standard = nav.standardAppearance, edge = nav.scrollEdgeAppearance
            let compact = nav.compactAppearance, compactEdge = nav.compactScrollEdgeAppearance
            restore = { [weak nav] in
                nav?.standardAppearance = standard
                nav?.scrollEdgeAppearance = edge
                nav?.compactAppearance = compact
                nav?.compactScrollEdgeAppearance = compactEdge
                nav?.tintColor = tint
            }
            apply = { [weak nav] style in
                let finish = BarTheme.titleBarImage(style)
                let ink = UIColor(finish == nil ? style.ink : style.titleBarInk)
                @MainActor func themed(_ base: UINavigationBarAppearance) -> UINavigationBarAppearance {
                    let value = base.copy()
                    value.backgroundEffect = nil
                    value.backgroundImage = finish
                    value.backgroundColor = UIColor(style.adaptive(2))
                    let design: UIFontDescriptor.SystemDesign
                    switch style.type {
                    case .rounded: design = .rounded
                    case .monospaced: design = .monospaced
                    case .serif: design = .serif
                    default: design = .default
                    }
                    for (key, textStyle) in [(\UINavigationBarAppearance.titleTextAttributes, UIFont.TextStyle.headline),
                                             (\UINavigationBarAppearance.largeTitleTextAttributes, .largeTitle)] {
                        let font = UIFont.preferredFont(forTextStyle: textStyle, compatibleWith: nav?.traitCollection)
                        if let descriptor = font.fontDescriptor.withDesign(design)?.withSymbolicTraits(.traitBold) {
                            value[keyPath: key][.font] = UIFont(descriptor: descriptor, size: 0)
                        }
                    }
                    value.shadowColor = UIColor(style.accent.opacity(0.45))
                    value.titleTextAttributes[.foregroundColor] = ink
                    value.largeTitleTextAttributes[.foregroundColor] = ink
                    return value
                }
                nav?.standardAppearance = themed(standard)
                nav?.scrollEdgeAppearance = themed(edge ?? standard)
                nav?.compactAppearance = themed(compact ?? standard)
                nav?.compactScrollEdgeAppearance = themed(compactEdge ?? compact ?? standard)
                nav?.tintColor = finish == nil ? UIColor(style.accent) : ink
            }
            sizeRegistration = nav.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
                [weak self] (_: UINavigationBar, _: UITraitCollection) in
                guard let self, let style = self.current else { return }
                self.apply(style)
            }
        } else if let toolbar = bar as? UIToolbar {
            let standard = toolbar.standardAppearance, edge = toolbar.scrollEdgeAppearance
            let compact = toolbar.compactAppearance, compactEdge = toolbar.compactScrollEdgeAppearance
            restore = { [weak toolbar] in
                toolbar?.standardAppearance = standard
                toolbar?.scrollEdgeAppearance = edge
                toolbar?.compactAppearance = compact
                toolbar?.compactScrollEdgeAppearance = compactEdge
                toolbar?.tintColor = tint
            }
            apply = { [weak toolbar] style in
                @MainActor func themed(_ base: UIToolbarAppearance) -> UIToolbarAppearance {
                    let value = base.copy()
                    value.backgroundEffect = nil
                    value.backgroundImage = nil
                    value.backgroundColor = UIColor(style.adaptive(2))
                    value.shadowColor = UIColor(style.accent.opacity(0.45))
                    return value
                }
                toolbar?.standardAppearance = themed(standard)
                toolbar?.scrollEdgeAppearance = themed(edge ?? standard)
                toolbar?.compactAppearance = themed(compact ?? standard)
                toolbar?.compactScrollEdgeAppearance = themed(compactEdge ?? compact ?? standard)
                toolbar?.tintColor = UIColor(style.accent)
            }
        } else if let tab = bar as? UITabBar {
            let standard = tab.standardAppearance, edge = tab.scrollEdgeAppearance
            let normal = tab.unselectedItemTintColor
            restore = { [weak tab] in
                tab?.standardAppearance = standard
                tab?.scrollEdgeAppearance = edge
                tab?.unselectedItemTintColor = normal
                tab?.tintColor = tint
            }
            apply = { [weak tab] style in
                @MainActor func themed(_ base: UITabBarAppearance) -> UITabBarAppearance {
                    let value = base.copy()
                    value.backgroundColor = UIColor(style.adaptive(2))
                    value.backgroundEffect = nil
                    value.backgroundImage = nil
                    value.shadowColor = UIColor(style.accent.opacity(0.45))
                    return value
                }
                tab?.standardAppearance = themed(standard)
                tab?.scrollEdgeAppearance = themed(edge ?? standard)
                tab?.unselectedItemTintColor = UIColor(style.ink.opacity(0.75))
                tab?.tintColor = UIColor(style.accent)
            }
        } else {
            restore = { [weak bar] in bar?.tintColor = tint }
            apply = { [weak bar] style in bar?.tintColor = UIColor(style.accent) }
        }
    }

    static func attach(_ view: UIView, owner: ObjectIdentifier, style: ConsoleStyle) {
        let theme = themes.object(forKey: view) ?? BarTheme(view)
        themes.setObject(theme, forKey: view)
        if let index = theme.owners.firstIndex(where: { $0.id == owner }) {
            theme.owners[index].style = style
        } else {
            theme.owners.append((owner, style))
        }
        theme.refresh()
    }

    private func refresh() {
        guard let style = owners.last?.style, current != style else { return }
        current = style
        apply(style)
    }

    static func detach(_ view: UIView, owner: ObjectIdentifier) {
        guard let theme = themes.object(forKey: view) else { return }
        theme.owners.removeAll { $0.id == owner }
        if theme.owners.isEmpty {
            if let registration = theme.sizeRegistration { view.unregisterForTraitChanges(registration) }
            themes.removeObject(forKey: view)
            theme.restore()
        } else {
            theme.refresh()
        }
    }
}

/// Limit changes to enclosing UIKit containers. Never change the global appearance proxy.
struct ConsoleBarHost: UIViewControllerRepresentable {
    let style: ConsoleStyle
    final class Host: UIViewController {
        private let bars = NSHashTable<UIView>.weakObjects()
        var style: ConsoleStyle?
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            refresh()
        }
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            releaseBars()
        }
        func refresh() {
            guard let style, viewIfLoaded?.window != nil else { return }
            let visible: [UIView] = [navigationController?.navigationBar, navigationController?.toolbar,
                                     tabBarController?.tabBar].compactMap { $0 }
            for bar in bars.allObjects where !visible.contains(bar) {
                BarTheme.detach(bar, owner: ObjectIdentifier(self))
                bars.remove(bar)
            }
            for bar in visible {
                bars.add(bar)
                BarTheme.attach(bar, owner: ObjectIdentifier(self), style: style)
            }
        }
        func releaseBars() {
            for bar in bars.allObjects { BarTheme.detach(bar, owner: ObjectIdentifier(self)) }
            bars.removeAllObjects()
        }
    }
    func makeUIViewController(context: Context) -> Host { Host() }
    func updateUIViewController(_ controller: Host, context: Context) {
        controller.style = style
        controller.refresh()
    }
    static func dismantleUIViewController(_ controller: Host, coordinator: ()) { controller.releaseBars() }
}

extension View {
    /// Place inside a navigation destination, including separately hosted UIKit screens.
    public func consoleNavigationBars() -> some View { modifier(NavigationBarHost()) }
}

private struct NavigationBarHost: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    func body(content: Content) -> some View {
        content.background {
            if let style {
                ConsoleBarHost(style: style).frame(width: 0, height: 0)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
#else
extension View {
    public func consoleNavigationBars() -> some View { self }
}
#endif

#if os(iOS)
/// A modal confirmation for app-owned actions. Keep native presentation for
/// Classic and standard controls. Interactive dismissal never confirms.
private struct ConsoleConfirmation: ViewModifier {
    let title: String
    let message: String
    let actionTitle: String
    let destructive: Bool
    @Binding var presented: Bool
    let action: () -> Void
    @Environment(\.appConsoleStyle) private var style
    @State private var accepted = false
    // A native alert is a real presentation choice, distinct from having no snapshot yet.
    private struct Presentation {
        let style: ConsoleStyle?
    }
    @State private var snapshot: Presentation?

    private var shownStyle: ConsoleStyle? {
        if let snapshot { return snapshot.style }
        return style
    }

    private func presentation(custom: Bool) -> Binding<Bool> {
        Binding(get: { presented && (shownStyle != nil) == custom },
                set: { if (shownStyle != nil) == custom { presented = $0 } })
    }

    func body(content: Content) -> some View {
        content.alert(Text(title), isPresented: presentation(custom: false)) {
            Button("Cancel", role: .cancel) {}
            Button(actionTitle, role: destructive ? .destructive : nil, action: action)
        } message: { Text(message) }
        .fullScreenCover(isPresented: presentation(custom: true), onDismiss: {
            guard accepted else { return }
            accepted = false
            action()
        }) {
            if let style = shownStyle {
                ZStack {
                    Color.black.opacity(0.52).ignoresSafeArea().accessibilityHidden(true)
                    ViewThatFits(in: .vertical) {
                        panel(style).fixedSize(horizontal: false, vertical: true)
                        ScrollView { panel(style) }
                    }.padding()
                }
                .environment(\.appConsoleStyle, style)
                .presentationBackground(.clear)
                .accessibilityAction(.escape) { presented = false }
            }
        }
        .onChange(of: presented, initial: true) { _, visible in
            snapshot = visible ? Presentation(style: style) : nil
        }
    }

    private func panel(_ style: ConsoleStyle) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text(message).font(.body).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack { actions(style) }.fixedSize(horizontal: true, vertical: false)
                VStack { actions(style) }
            }.frame(maxWidth: .infinity)
        }
        .padding(20).frame(maxWidth: 410).consoleDialogPanel()
    }

    @ViewBuilder private func actions(_ style: ConsoleStyle) -> some View {
        Button(role: .cancel) { presented = false } label: {
            Text("Cancel").padding(.horizontal, 18).frame(minHeight: 44).consoleKey(.secondary, style: style)
        }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
        Button(role: destructive ? .destructive : nil) {
            guard presented else { return }
            accepted = true
            presented = false
        } label: {
            Text(actionTitle).padding(.horizontal, 18).frame(minHeight: 44)
                .consoleKey(destructive ? .quit : .resume, style: style)
        }.buttonStyle(.plain)
    }
}
#endif

extension View {
    public func consoleConfirmation(_ title: String, message: String, isPresented: Binding<Bool>,
                                    actionTitle: String, destructive: Bool = true,
                                    action: @escaping () -> Void) -> some View {
        #if os(iOS)
        modifier(ConsoleConfirmation(title: title, message: message, actionTitle: actionTitle,
                                     destructive: destructive, presented: isPresented, action: action))
        #else
        alert(Text(title), isPresented: isPresented) {
            Button("Cancel", role: .cancel) {}
            Button(actionTitle, role: destructive ? .destructive : nil, action: action)
        } message: { Text(message) }
        #endif
    }
}

#if canImport(UIKit)
import UIKit

extension UIAlertController {
    /// Respect UIKit's native destructive colors, focus and presentation.
    @MainActor public func applyConsoleTint(_ style: ConsoleStyle?, defaults: UserDefaults = .standard) {
        let scope = ConsoleWidgetScope(stored: defaults.string(forKey: ConsoleWidgetScope.defaultsKey))
        guard let style = scope.appStyle(style) else { return }
        view.tintColor = UIColor(style.accent)
    }
}
#endif
