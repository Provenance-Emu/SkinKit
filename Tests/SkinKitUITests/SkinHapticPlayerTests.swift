#if canImport(UIKit) && !os(tvOS) && !os(visionOS)
@testable import SkinKitUI
import SkinKitCore
import UIKit
import XCTest

/// Control haptics play from generators that outlive the views (`SkinHapticPlayer`).
@MainActor
final class SkinHapticPlayerTests: XCTestCase {
    func testAStyleKeepsOneGeneratorForTheSession() {
        let first = SkinHapticPlayer.generator(.rigid)
        SkinHapticPlayer.impact(.rigid, intensity: 0.5)
        SkinHapticPlayer.warmUp()
        XCTAssertTrue(SkinHapticPlayer.generator(.rigid) === first)
    }

    func testEachStyleHasItsOwnGenerator() {
        XCTAssertFalse(SkinHapticPlayer.generator(.soft) === SkinHapticPlayer.generator(.medium))
    }

    /// An intensity outside 0...1 is clamped, not passed to UIKit.
    func testOutOfRangeIntensitiesDoNotTrap() {
        SkinHapticPlayer.impact(.medium, intensity: 4)
        SkinHapticPlayer.impact(.medium, intensity: -1)
        SkinHapticPlayer.selection()
    }

    /// Every style a skin can name is warmed, so none is cold on its first press.
    func testEveryStyleASkinCanNameIsWarmed() {
        for name in ["light", "medium", "heavy", "soft", "rigid", "unknown"] {
            let style = DeltaSkinHaptic(style: name, intensity: 1).feedbackStyle
            XCTAssertTrue(SkinHapticPlayer.defaultStyles.contains(style), name)
        }
    }

    func testAnyHapticThatCouldPlayCountsForWarmUp() {
        // Vibration off and no scaled preference: nothing plays.
        let off = DeltaSkinInteractionSettings(isButtonVibrationEnabled: { false })
        XCTAssertFalse(off.playsHaptics(atAnyOf: [1.0, 0.6]))
        // A scaled preference that mutes the strongest haptic but not a weaker one.
        let partial = DeltaSkinInteractionSettings(isButtonVibrationEnabled: { false },
                                                   scaledHapticIntensity: { $0 < 1 ? $0 : nil })
        XCTAssertTrue(partial.playsHaptics(atAnyOf: [1.0, 0.6]))
        XCTAssertFalse(partial.playsHaptics(atAnyOf: [1.0]))
        // Vibration on: a control's own haptic plays whatever the scaled preference says.
        let own = DeltaSkinInteractionSettings(isButtonVibrationEnabled: { true }, scaledHapticIntensity: { _ in nil })
        XCTAssertTrue(own.playsHaptics(atAnyOf: [1.0]))
    }

    func testASkinHapticPlaysFromAnyThread() async {
        DeltaSkinHaptic(style: "heavy", intensity: 1).play()
        await Task.detached { DeltaSkinHaptic(style: "selection", intensity: 1).play() }.value
    }
}
#endif
