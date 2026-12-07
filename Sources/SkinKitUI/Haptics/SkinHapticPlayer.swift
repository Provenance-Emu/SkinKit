#if canImport(UIKit) && !os(tvOS) && !os(visionOS)
import UIKit

/// Plays control haptics from generators that live for the session.
///
/// A `UIFeedbackGenerator` only fires on time when the Taptic Engine is awake, and `prepare()` is
/// what wakes it. The engine needs a moment to come up and goes idle again a few seconds later.
/// A generator made at the moment of the press, or one held as a `let` on a SwiftUI view struct
/// (rebuilt whenever the view's state changes) and prepared once in `onAppear`, is cold for most
/// presses, and a tap on a cold engine lands late.
///
/// Here there is one generator per style. Each is prepared again after it fires, so the next press
/// in a run finds the engine awake. Call `warmUp()` when controls come on screen, so the first
/// press is warm too. The first press after several idle seconds can still land on a cold engine.
///
/// This type decides nothing about whether a haptic should play: callers apply
/// `DeltaSkinInteractionSettings` (or their own preference) first.
@MainActor
public enum SkinHapticPlayer {
    private static var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// The styles `warmUp()` prepares when none are given: the ones skin controls play by default.
    public static let defaultStyles: [UIImpactFeedbackGenerator.FeedbackStyle] = [.rigid, .medium, .soft]

    /// The session's generator for `style`.
    static func generator(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let existing = impacts[style] { return existing }
        let created = UIImpactFeedbackGenerator(style: style)
        impacts[style] = created
        return created
    }

    /// Wakes the Taptic Engine for `styles` and the selection tick. Cheap to call often.
    public static func warmUp(_ styles: [UIImpactFeedbackGenerator.FeedbackStyle] = defaultStyles) {
        for style in styles { generator(style).prepare() }
        selectionGenerator.prepare()
    }

    /// An impact of `style` at `intensity` (clamped to 0...1).
    public static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat = 1) {
        let impact = generator(style)
        impact.impactOccurred(intensity: max(0, min(1, intensity)))
        impact.prepare()
    }

    /// `warmUp()` when the user's settings would play a button haptic
    /// (`DeltaSkinInteractionSettings.hapticIntensity`), so a muted app leaves the engine asleep.
    public static func warmUpIfEnabled(_ styles: [UIImpactFeedbackGenerator.FeedbackStyle] = defaultStyles) {
        guard DeltaSkinInteractionSettings.current.hapticIntensity(1) != nil else { return }
        warmUp(styles)
    }

    /// A selection tick.
    public static func selection() {
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    /// A notification haptic. Not prepared again afterwards: these are rare, one-off events.
    public static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        notificationGenerator.notificationOccurred(type)
    }
}
#endif
