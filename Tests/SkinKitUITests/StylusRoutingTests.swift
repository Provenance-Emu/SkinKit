#if os(iOS)
import SwiftUI
import UIKit
import Testing
import SkinKitCore
@testable import SkinKitUI

extension UIKitSerial {
    @MainActor @Suite(.serialized)
    struct StylusRoutingTests {
        let traits = DeltaSkinTraits(device: .iphone, displayType: .edgeToEdge, orientation: .portrait)
        func mount(_ view: some View) async throws -> UIWindow {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 440, height: 956))
            window.rootViewController = UIHostingController(rootView: view.ignoresSafeArea())
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .seconds(1))
            return window
        }
        func detector(_ view: UIView) -> MultiTouchView.TouchDetectingView? {
            if let found = view as? MultiTouchView.TouchDetectingView { return found }
            return view.subviews.lazy.compactMap { detector($0) }.first
        }

        private func makeSkin(_ game: String, in dir: URL) throws -> DeltaSkin {
            let json = """
                {"name":"Stylus","identifier":"test.\(game)","gameTypeIdentifier":"\(game)",
                  "representations":{"iphone":{"edgeToEdge":{"portrait":{
                  "mappingSize":{"width":440,"height":956},"assets":{"large":"panel.png"},
                  "screens":[{"inputFrame":{"x":0,"y":0,"width":256,"height":192},
                  "outputFrame":{"x":20,"y":0,"width":400,"height":300}},
                             {"inputFrame":{"x":0,"y":192,"width":256,"height":192},
                  "outputFrame":{"x":20,"y":310,"width":400,"height":300}}],
                  "items":[{"inputs":{"x":"touchScreenX","y":"touchScreenY"},
                  "frame":{"x":20,"y":310,"width":400,"height":300}},
                           {"inputs":{"up":"up","down":"down","left":"left","right":"right"},
                  "frame":{"x":10,"y":650,"width":200,"height":200}},
                           {"inputs":["toggleAltRepresentations"],
                  "frame":{"x":20,"y":0,"width":400,"height":300}},
                           {"inputs":["a"],
                  "frame":{"x":300,"y":650,"width":90,"height":90}}]}}}}}
                """
            let info = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
            let url = try TestSupport.writeSkin(
                info: info, files: ["panel.png": TestSupport.makeOpaquePNG()], in: dir)
            return try DeltaSkin(fileURL: url)
        }

        @Test(arguments: ["com.rileytestut.delta.game.ds", "public.aoshuang.game.3ds"])
        func stylus(_ game: String) async throws {
            let dir = try TestSupport.makeScratch()
            defer { try? FileManager.default.removeItem(at: dir) }
            let skin = try makeSkin(game, in: dir)
            let input = DeltaSkinPreviewInputHandler()
            let window = try await mount(
                DeltaSkinView(skin: skin, traits: traits, isInEmulator: true, inputHandler: input))
            defer { window.isHidden = true }
            let view = try #require(detector(window))
            let handler = try #require(view.touchHandler)
            // Inject the same contact through the mounted overlay throughout the drag.
            let touch = UITouch()
            func send(_ phase: MultiTouchPhase, _ posX: CGFloat, _ posY: CGFloat) {
                handler(phase, [TouchPoint(touch: touch, location: CGPoint(x: posX, y: posY))])
            }
            #expect(view.bounds.size == CGSize(width: 440, height: 956))
            send(.began, 70, 460)
            let point = try #require(input.ndsTouch)
            #expect(abs(point.x - 0.125) < 0.01 && abs(point.y - 0.5) < 0.01)
            #expect(input.pressedButtons.isEmpty)
            send(.moved, 110, 670)
            #expect(input.ndsTouch == nil && input.pressedButtons.isEmpty)
            send(.moved, 340, 700)
            #expect(input.pressedButtons.isEmpty)
            send(.moved, 220, 460)
            #expect(input.ndsTouch != nil)
            send(.ended, 220, 460)
            #expect(input.ndsTouch == nil)
            send(.began, 340, 700)
            #expect(input.pressedButtons.contains("a"))
            send(.ended, 340, 700)
            // A swapped display can have a deliberate system hotspot (Ignited layout toggle).
            input.dsScreensSwapped = true
            send(.began, 220, 150)
            #expect(input.altRepresentationsToggleCount == 1)
            #expect(input.ndsTouch == nil)
            send(.ended, 220, 150)
        }

    }
}
#endif
