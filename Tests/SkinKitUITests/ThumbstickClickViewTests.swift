#if os(iOS)
import Foundation
import SkinKit2Core
import SkinKit2Render
import Testing
@testable import SkinKitUI

@MainActor
struct ThumbstickClickViewTests {
    @Test("Resizing during a click replaces the active hit areas")
    func resizeDuringClick() throws {
        func tester(offset: Int) throws -> Skin2HitTester {
            let document = try Skin2Document.load(data: Data("""
            { "formatVersion": "2.0", "identifier": "test", "name": "Test", "gameTypes": ["psx"],
              "reference": { "shortSide": 390, "minScale": 1, "maxScale": 1 },
              "root": { "type": "group", "children": [
                { "type": "control", "id": "stick", "kind": "thumbstick", "input": "leftThumbstick", "click": "l3",
                  "layout": { "size": { "width": 60, "height": 60 }, "anchor": { "x": "leading", "y": "top", "to": "safeArea" },
                              "offset": { "x": \(offset), "y": 20 } } }
              ] } }
            """.utf8))
            return Skin2HitTester(Skin2Resolver.resolve(document, in: Skin2Environment(size: .init(width: 390, height: 844))))
        }
        let old = try tester(offset: 20)
        let moved = try tester(offset: 200)
        let view = Skin2TouchUIView(tester: old)
        view.bounds.size = CGSize(width: 390, height: 844)
        let oldControl = try #require(old.control(id: "stick"))
        let newControl = try #require(moved.control(id: "stick"))
        let oldPoint = CGPoint(x: oldControl.hitFrame.midX, y: oldControl.hitFrame.midY)
        let newPoint = CGPoint(x: newControl.hitFrame.midX, y: newControl.hitFrame.midY)
        #expect(view.point(inside: oldPoint, with: nil))
        #expect(!view.point(inside: newPoint, with: nil))
        view.pulseClick(oldControl)
        view.update(tester: moved)
        view.layoutSubviews()
        #expect(!view.point(inside: oldPoint, with: nil))
        #expect(view.point(inside: newPoint, with: nil))
    }

    @Test("Detaching mid-click releases the same host that received the press")
    func detachDuringClick() async throws {
        let document = try Skin2Document.load(data: Data("""
        { "formatVersion": "2.0", "identifier": "test", "name": "Test", "gameTypes": ["psx"],
          "reference": { "shortSide": 390, "minScale": 1, "maxScale": 1 },
          "root": { "type": "group", "children": [
            { "type": "control", "id": "stick", "kind": "thumbstick", "input": "leftThumbstick", "click": "l3" }
          ] } }
        """.utf8))
        let tester = Skin2HitTester(Skin2Resolver.resolve(document, in: Skin2Environment(size: .init(width: 390, height: 844))))
        let view = Skin2TouchUIView(tester: tester)
        var events: [Bool] = []
        view.onClick = { if let edge = $0.stickClickPressed { events.append(edge) } }
        view.pulseClick(try #require(tester.control(id: "stick")))
        view.onClick = { _ in Issue.record("The replacement host received an unmatched release") }
        view.didMoveToWindow()
        #expect(events == [true, false])
        try await Task.sleep(for: .milliseconds(80))
        #expect(events == [true, false])
    }
}
#endif
