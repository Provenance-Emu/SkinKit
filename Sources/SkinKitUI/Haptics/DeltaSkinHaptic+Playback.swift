#if canImport(UIKit) && !os(tvOS)
import UIKit
import SkinKitCore

public extension DeltaSkinHaptic {
    #if !os(visionOS)
    /// Map style string to UIImpactFeedbackGenerator.FeedbackStyle
    var feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle {
        switch style.lowercased() {
        case "light":  return .light
        case "heavy":  return .heavy
        case "soft":   return .soft
        case "rigid":  return .rigid
        default:       return .medium
        }
    }

    #endif

    /// Play this haptic, respecting user preferences (`DeltaSkinInteractionSettings.isButtonVibrationEnabled`;
    /// Provenance gated this on `Defaults[.buttonVibration]`).
    ///
    /// Plays from `SkinHapticPlayer`'s session generators, so the press does not wait for a new
    /// generator to wake the Taptic Engine. Safe to call from any thread; off the main thread the
    /// haptic is handed to it.
    func play() {
        #if !os(visionOS)
        guard DeltaSkinInteractionSettings.current.isButtonVibrationEnabled() else { return }
        let isSelection = style.lowercased() == "selection"
        let style = feedbackStyle
        let intensity = CGFloat(intensity)
        let fire: @MainActor @Sendable () -> Void = {
            if isSelection {
                SkinHapticPlayer.selection()
            } else {
                SkinHapticPlayer.impact(style, intensity: intensity)
            }
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated { fire() }
        } else {
            DispatchQueue.main.async { fire() }
        }
        #endif
    }
}
#endif
