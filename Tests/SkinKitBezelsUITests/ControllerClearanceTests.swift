//
//  ControllerClearanceTests.swift
//  SkinKitBezelsUI
//
//  Whose TV is carried on under a clamshell controller, and one drawing for two views.
//

#if os(iOS)
import CoreGraphics
import Foundation
import SkinKitBezels
import Testing
@testable import SkinKitBezelsUI

@MainActor
@Suite("ControllerClearance", .serialized)
struct ControllerClearanceTests {
    static let window = CGSize(width: 393, height: 298)

    static func layout(obscured: CGFloat) throws -> (TVBezel, TVBezelLayout) {
        let bezel = try #require(TVBezelCatalog.bundled.first { $0.id == "living-room-tv" })
        let layout = try #require(TVBezelLayout(bezel: bezel, container: window, pictureAspect: CGSize(width: 4, height: 3),
                                                seat: .back, safeAreaTop: 59, bottomObscured: obscured))
        return (bezel, layout)
    }

    @Test("A room that runs under the window is carried on, and leaves with its owner")
    func ownership() throws {
        let clearance = ControllerClearance.shared
        let (bezel, layout) = try Self.layout(obscured: 554)
        clearance.showArtwork(bezel: bezel, layout: layout, owner: "first")
        #expect(clearance.artwork?.layout == layout)
        // Another view leaving does not take the room away.
        clearance.hideArtwork(owner: "second")
        #expect(clearance.artwork != nil)
        clearance.hideArtwork(owner: "first")
        #expect(clearance.artwork == nil)
    }

    @Test("A room that stays inside its window is not carried on")
    func noOverflow() throws {
        let clearance = ControllerClearance.shared
        let (bezel, covered) = try Self.layout(obscured: 554)
        clearance.showArtwork(bezel: bezel, layout: covered, owner: "view")
        let (_, plain) = try Self.layout(obscured: 0)
        clearance.showArtwork(bezel: bezel, layout: plain, owner: "view")
        #expect(clearance.artwork == nil)
    }

    @Test("Two views of one TV draw it once")
    func sharedImage() async {
        let counter = Counter()
        let key = "ControllerClearanceTests.sharedImage"
        let render: @Sendable () -> CGImage? = {
            counter.increment()
            return CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                             space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        async let first = TVBezelArtworkImages.shared.image(key: key, render: render)
        async let second = TVBezelArtworkImages.shared.image(key: key, render: render)
        let images = await [first, second]
        #expect(images[0] != nil && images[0] === images[1])
        #expect(counter.value == 1)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
#endif
