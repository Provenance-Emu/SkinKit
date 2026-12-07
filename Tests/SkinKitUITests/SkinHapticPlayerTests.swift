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

    func testASkinHapticPlaysFromAnyThread() async {
        DeltaSkinHaptic(style: "heavy", intensity: 1).play()
        await Task.detached { DeltaSkinHaptic(style: "selection", intensity: 1).play() }.value
    }
}
#endif
