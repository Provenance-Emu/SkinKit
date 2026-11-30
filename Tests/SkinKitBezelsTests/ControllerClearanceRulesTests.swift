//
//  ControllerClearanceRulesTests.swift
//  SkinKitBezels
//

import CoreGraphics
import Foundation
import Testing
@testable import SkinKitBezels

@Suite("ControllerClearanceRules")
struct ControllerClearanceRulesTests {

    @Test("An upright phone is covered by what the pad covers")
    func portrait() {
        #expect(ControllerClearanceRules.inset(cover: 230, displayHeight: 852, isPortrait: true) == 230)
    }

    @Test("The app always keeps a third of the screen")
    func capped() {
        #expect(ControllerClearanceRules.inset(cover: 900, displayHeight: 852, isPortrait: true) == 568)
    }

    @Test("Nothing is covered on its side, or with no pad")
    func none() {
        #expect(ControllerClearanceRules.inset(cover: 230, displayHeight: 393, isPortrait: false) == 0)
        #expect(ControllerClearanceRules.inset(cover: 0, displayHeight: 852, isPortrait: true) == 0)
    }

    @Test("The stored style falls back to the default")
    func style() throws {
        let defaults = try #require(UserDefaults(suiteName: "ControllerClearanceRulesTests"))
        defaults.removePersistentDomain(forName: "ControllerClearanceRulesTests")
        #expect(ControllerClearanceStyle.stored(in: defaults) == .gradientClock)
        defaults.set("nonsense", forKey: ControllerClearanceStyle.defaultsKey)
        #expect(ControllerClearanceStyle.stored(in: defaults) == .gradientClock)
        defaults.set(ControllerClearanceStyle.black.rawValue, forKey: ControllerClearanceStyle.defaultsKey)
        #expect(ControllerClearanceStyle.stored(in: defaults) == .black)
    }
}
