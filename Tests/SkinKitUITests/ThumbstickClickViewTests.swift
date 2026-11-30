#if os(iOS)
import Foundation
import SkinKit2Core
import SkinKit2Render
import Testing
@testable import SkinKitUI

@MainActor
struct ThumbstickClickViewTests {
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
