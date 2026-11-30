//
//  ControllerClearanceRules.swift
//  SkinKitBezels
//
//  How much of a phone's screen is kept clear for a controller folded over its bottom.
//

import CoreGraphics
import Foundation

/// What is drawn on the part of the screen a clamshell controller covers. Most of it is
/// behind the pad, but its edges and gaps still show the screen.
@frozen public enum ControllerClearanceStyle: String, CaseIterable, Sendable {
    /// Nothing: the covered part stays black.
    case black
    /// The app's colour fading to black; under a TV, the TV's room carried on.
    case gradient
    /// `gradient`, with the time at the top of it.
    case gradientClock

    /// The `UserDefaults` key the style is stored under (its raw value).
    public static let defaultsKey = "skinkit.controllerClearance.style"
    public static let `default` = ControllerClearanceStyle.gradientClock

    /// The stored style, or the default when none or an unknown one is stored.
    public static func stored(in defaults: UserDefaults = .standard) -> ControllerClearanceStyle {
        defaults.string(forKey: defaultsKey).flatMap(ControllerClearanceStyle.init(rawValue:)) ?? .default
    }

    /// The style's name in a menu.
    public var displayName: String {
        switch self {
        case .black: return String(localized: "Black")
        case .gradient: return String(localized: "Gradient")
        case .gradientClock: return String(localized: "Gradient and Clock")
        }
    }
}

@frozen public enum ControllerClearanceRules {
    /// The most of a display's height a cover may take: the app always keeps a third.
    public static let maximumShare: CGFloat = 2.0 / 3.0

    /// How much of the bottom of a display `displayHeight` tall is kept clear for a
    /// controller that covers `cover` of it, both in points. Only an upright phone is
    /// covered: in any other orientation the pad is not over the screen.
    public static func inset(cover: CGFloat, displayHeight: CGFloat, isPortrait: Bool) -> CGFloat {
        guard isPortrait, cover > 0, displayHeight > 0 else { return 0 }
        return min(cover, (displayHeight * maximumShare).rounded())
    }
}
