//
//  ControllerClearance.swift
//  SkinKitBezelsUI
//
//  Keeps an app above a controller folded over the bottom of a phone, and draws the part
//  of the screen the controller covers.
//

#if os(iOS)
import Combine
import SkinKitBezels
import SwiftUI
import UIKit

/// Keeps the whole app above a clamshell controller: one the phone docks into upright, so
/// the pad folds up over the bottom of the screen.
///
/// While a cover is set and the phone is upright, the app's full-screen windows end above
/// the covered strip, so the library, sheets, alerts and the game all stay visible. The
/// windows are shortened rather than the root view padded: sheets and alerts are presented
/// outside the root view and would not inherit a safe-area padding.
///
/// The strip is not left empty. A window behind the app's draws it: the room of the TV on
/// screen carried on under the pad (`controllerClearanceArtwork`), the app's own view
/// (`setFill`), or a gradient of `tint` with the time (`ControllerClearanceStyle`).
///
/// The app says how much is covered; which controllers cover what is not SkinKit's to know:
///
///     ControllerClearance.shared.start()
///     ControllerClearance.shared.setCover(points: 230)   // when a pad connects
///     ControllerClearance.shared.setCover(points: 0)     // when it leaves
@MainActor
public final class ControllerClearance: ObservableObject {
    public static let shared = ControllerClearance()

    /// What the app said the controller covers, in points; 0 with no controller.
    @Published public private(set) var coverPoints: CGFloat = 0

    /// How much of the bottom of the screen is kept clear right now, in points: the cover
    /// while the phone is upright, 0 otherwise. Pass it to `TVBezelLayout` as
    /// `bottomObscured`.
    @Published public private(set) var coveredHeight: CGFloat = 0

    /// The colour the default fill fades from.
    @Published public var tint: Color = .accentColor

    /// A TV whose room carries on under the app's window.
    struct Artwork: Equatable {
        let bezel: TVBezel
        let layout: TVBezelLayout
    }

    @Published private(set) var artwork: Artwork?
    @Published private(set) var fill: ((ControllerClearanceStrip) -> AnyView)?

    private var artworkOwner: AnyHashable?
    private var subscriptions = Set<AnyCancellable>()
    private var sceneObservers: [ObjectIdentifier: NSKeyValueObservation] = [:]
    private let managedWindows = NSHashTable<UIWindow>.weakObjects()
    private var backdrops: [ObjectIdentifier: ClearanceBackdropWindow] = [:]
    private var started = false

    private init() {}

    /// Starts keeping windows clear of the cover. Call once, at launch; it does nothing on
    /// anything but a phone.
    public func start() {
        guard !started, UIDevice.current.userInterfaceIdiom == .phone else { return }
        started = true
        let center = NotificationCenter.default
        for name in [UIScene.didActivateNotification, UIScene.didDisconnectNotification,
                     UIWindow.didBecomeKeyNotification, UIWindow.didBecomeVisibleNotification] {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
                .store(in: &subscriptions)
        }
        refresh()
    }

    /// Says how much of the bottom of an upright phone the controller covers, in points;
    /// 0 when there is no such controller.
    public func setCover(points: CGFloat) {
        let points = max(0, points)
        guard points != coverPoints else { return }
        coverPoints = points
        refresh()
    }

    /// Draws the covered strip with the app's own view instead of the gradient and clock.
    /// The view is given the strip to fill; a TV's room still takes its place while one is
    /// on screen, and the `black` style still hides it.
    public func setFill<Content: View>(@ViewBuilder _ content: @escaping (ControllerClearanceStrip) -> Content) {
        fill = { AnyView(content($0)) }
    }

    /// Goes back to the gradient and clock.
    public func removeFill() {
        fill = nil
    }

    /// Carries `bezel`'s room on under the app's window. Only a layout whose artwork runs
    /// past its container (`TVBezelLayout.artworkOverflow`) is shown. `owner` is whoever
    /// shows the TV, so that one view leaving does not take another's room away.
    public func showArtwork(bezel: TVBezel, layout: TVBezelLayout, owner: AnyHashable) {
        guard layout.artworkOverflow > 0 else {
            hideArtwork(owner: owner)
            return
        }
        artworkOwner = owner
        let next = Artwork(bezel: bezel, layout: layout)
        if artwork != next { artwork = next }
    }

    public func hideArtwork(owner: AnyHashable) {
        guard artworkOwner == owner else { return }
        artworkOwner = nil
        artwork = nil
    }

    // MARK: - Windows

    private func refresh() {
        guard started else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowApplication }
        let live = Set(scenes.map(ObjectIdentifier.init))
        for id in Array(sceneObservers.keys) where !live.contains(id) { sceneObservers[id] = nil }
        for (id, window) in backdrops where !live.contains(id) {
            window.isHidden = true
            backdrops[id] = nil
        }
        for scene in scenes where sceneObservers[ObjectIdentifier(scene)] == nil {
            // A rotation changes the scene's geometry without any notification.
            sceneObservers[ObjectIdentifier(scene)] = scene.observe(\.effectiveGeometry, options: [.new]) { [weak self] scene, _ in
                MainActor.assumeIsolated {
                    self?.apply(to: scene)
                    // During a rotation a window's frame lags the scene's: go again once it
                    // has settled, with the transition when there is one and after this turn
                    // of the run loop when there is not.
                    let again: () -> Void = { [weak self, weak scene] in
                        guard let scene else { return }
                        self?.apply(to: scene)
                    }
                    if let transition = scene.keyWindow?.rootViewController?.transitionCoordinator {
                        transition.animate(alongsideTransition: nil) { _ in again() }
                    } else {
                        DispatchQueue.main.async(execute: again)
                    }
                }
            }
        }
        scenes.forEach { apply(to: $0) }
    }

    /// Whether `window` is one the system owns (the keyboard and its accessories): those
    /// place themselves and are left alone.
    private static func isSystemWindow(_ window: UIWindow) -> Bool {
        let name = NSStringFromClass(type(of: window))
        return name.hasPrefix("UIText") || name.hasPrefix("UIRemote") || name.hasPrefix("UIInput")
    }

    private func apply(to scene: UIWindowScene) {
        let full = scene.coordinateSpace.bounds
        let inset = ControllerClearanceRules.inset(
            cover: coverPoints, displayHeight: full.height,
            isPortrait: scene.effectiveGeometry.interfaceOrientation == .portrait
        )
        let target = CGRect(origin: full.origin, size: CGSize(width: full.width, height: full.height - inset))
        // Said before the windows move, so the layout their new size asks for reads it.
        if coveredHeight != inset { coveredHeight = inset }

        for window in scene.windows where !(window is ClearanceBackdropWindow) && !Self.isSystemWindow(window) {
            // Keep hold of a window through landscape: its frame may lag the scene's.
            if coverPoints > 0 {
                guard window.frame == full || managedWindows.contains(window) else { continue }
                managedWindows.add(window)
            } else {
                guard managedWindows.contains(window) else { continue }
                managedWindows.remove(window)
            }
            if window.frame != target { window.frame = target }
        }

        updateBackdrop(for: scene, full: full, inset: inset)
    }

    private func updateBackdrop(for scene: UIWindowScene, full: CGRect, inset: CGFloat) {
        let id = ObjectIdentifier(scene)
        guard inset > 0 else {
            // Kept for the next time the phone is upright: only a scene that ends drops it.
            if let window = backdrops[id], !window.isHidden { window.isHidden = true }
            return
        }
        let window = backdrops[id] ?? {
            let window = ClearanceBackdropWindow(windowScene: scene)
            backdrops[id] = window
            return window
        }()
        if window.frame != full { window.frame = full }
        if window.isHidden { window.isHidden = false }
    }
}

/// The part of the screen a controller covers, handed to the app's own fill.
public struct ControllerClearanceStrip: Equatable, Sendable {
    /// The strip's size in points: the screen's width and the covered height.
    public let size: CGSize
}

/// The window behind the app's that draws the covered strip. It never takes touches, focus
/// or the key status; an app that walks its scene's windows can tell it by its type.
public final class ClearanceBackdropWindow: UIWindow {
    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        backgroundColor = .black
        let host = UIHostingController(rootView: ClearanceBackdropView())
        host.view.backgroundColor = .black
        rootViewController = host
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override public var canBecomeKey: Bool { false }
}

/// The covered strip's drawing, laid out on the whole screen so a TV's room lines up with
/// the one the app draws above it.
struct ClearanceBackdropView: View {
    @ObservedObject private var clearance = ControllerClearance.shared
    @AppStorage(ControllerClearanceStyle.defaultsKey) private var styleName = ControllerClearanceStyle.default.rawValue

    private var style: ControllerClearanceStyle { ControllerClearanceStyle(rawValue: styleName) ?? .default }

    var body: some View {
        GeometryReader { geometry in
            let strip = ControllerClearanceStrip(size: CGSize(width: geometry.size.width,
                                                              height: min(clearance.coveredHeight, geometry.size.height)))
            ZStack(alignment: .bottom) {
                Color.black
                if style != .black, strip.size.height > 0 {
                    if let artwork = clearance.artwork {
                        let frame = artwork.layout.artworkFrame
                        // Only the strip can be seen: the rest is behind the app's window.
                        Color.clear
                            .overlay {
                                TVBezelArtworkView(bezel: artwork.bezel, layout: artwork.layout)
                                    .frame(width: frame.width, height: frame.height)
                                    .position(x: frame.midX, y: frame.midY)
                            }
                            .mask(alignment: .bottom) { Rectangle().frame(height: strip.size.height) }
                    } else if let fill = clearance.fill {
                        fill(strip)
                            .frame(width: strip.size.width, height: strip.size.height)
                            .clipped()
                    } else {
                        ControllerClearanceDefaultFill(tint: clearance.tint, showsClock: style == .gradientClock)
                            .frame(width: strip.size.width, height: strip.size.height)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The fill an app gets without asking: its colour fading to black, and the time. An app
/// that draws its own strip (`ControllerClearance.setFill`) can still build on it.
public struct ControllerClearanceDefaultFill: View {
    let tint: Color
    let showsClock: Bool

    public init(tint: Color, showsClock: Bool = true) {
        self.tint = tint
        self.showsClock = showsClock
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.black
            LinearGradient(stops: [.init(color: tint.opacity(0.6), location: 0),
                                   .init(color: tint.opacity(0.22), location: 0.45),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            if showsClock {
                // The pad hides the middle of the strip: the time goes at its top edge.
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.88))
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                        .padding(.top, 12)
                }
            }
        }
    }
}

/// A menu row that chooses what the covered strip shows. It stores the choice itself.
public struct ControllerClearanceStylePicker: View {
    @AppStorage(ControllerClearanceStyle.defaultsKey) private var styleName = ControllerClearanceStyle.default.rawValue
    private let title: LocalizedStringKey

    public init(_ title: LocalizedStringKey = "Behind the Controller") {
        self.title = title
    }

    public var body: some View {
        Picker(title, selection: $styleName) {
            ForEach(ControllerClearanceStyle.allCases, id: \.rawValue) { style in
                Text(style.displayName).tag(style.rawValue)
            }
        }
    }
}

private struct ControllerClearanceArtworkModifier: ViewModifier {
    let bezel: TVBezel?
    let layout: TVBezelLayout?
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear(perform: publish)
            .onChange(of: bezel) { _, _ in publish() }
            .onChange(of: layout) { _, _ in publish() }
            .onDisappear { ControllerClearance.shared.hideArtwork(owner: owner) }
    }

    private func publish() {
        if let bezel, let layout {
            ControllerClearance.shared.showArtwork(bezel: bezel, layout: layout, owner: owner)
        } else {
            ControllerClearance.shared.hideArtwork(owner: owner)
        }
    }
}

public extension View {
    /// Carries the room of the TV this view shows on under a clamshell controller, while
    /// the view is on screen. `layout` must have been made with
    /// `bottomObscured: ControllerClearance.shared.coveredHeight` in a container that is the
    /// whole window; with `nil`, or a layout that does not run past its container, the
    /// strip goes back to the app's fill.
    func controllerClearanceArtwork(bezel: TVBezel?, layout: TVBezelLayout?) -> some View {
        modifier(ControllerClearanceArtworkModifier(bezel: bezel, layout: layout))
    }
}
#endif
