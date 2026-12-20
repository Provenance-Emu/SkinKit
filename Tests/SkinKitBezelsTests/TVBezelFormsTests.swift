//
//  TVBezelFormsTests.swift
//  SkinKitBezels
//
//  A built-in TV drawn for a portrait screen and for a widescreen picture.
//

import CoreGraphics
import Foundation
import Testing
import SkinKit2Core
@testable import SkinKitBezels

@Suite("TV forms: portrait and widescreen")
struct TVBezelFormsTests {

    static let phone = CGSize(width: 430, height: 932)
    static let tablet = CGSize(width: 820, height: 1180)
    static let phoneLandscape = CGSize(width: 932, height: 430)
    static let standard = CGSize(width: 4, height: 3)
    static let wide = CGSize(width: 16, height: 9)

    private func flatTube() throws -> TVBezel { try #require(TVBezelCatalog.bezel(id: "flat-tube-tv")) }

    private func aspect(_ rect: CGRect) -> CGFloat { rect.width / rect.height }

    /// The same rect to within half a point: a canvas is a whole number of points tall.
    private func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.maxX - b.maxX) < 0.5 && abs(a.maxY - b.maxY) < 0.5
    }

    @Test("In portrait the room is the whole screen and the tube is in its upper half", arguments: [phone, tablet])
    func portrait(container: CGSize) throws {
        let layout = try #require(TVBezelLayout(bezel: flatTube(), container: container, pictureAspect: Self.standard, seat: .back))
        let canvas = try #require(layout.canvas)
        #expect(layout.artworkFrame == CGRect(origin: .zero, size: container))
        #expect(canvas.height > canvas.width)
        #expect(layout.screenFrame.width > container.width * 0.75)
        #expect(layout.screenFrame.minY > 0)
        #expect(layout.screenFrame.maxY < container.height * 0.6)
        #expect(abs(layout.screenFrame.midX - container.width / 2) < 0.5)
        #expect(close(layout.pictureFrame, layout.screenFrame))
    }

    @Test("A wide picture fills a wide tube: no bars", arguments: [phone, tablet, phoneLandscape, CGSize(width: 1920, height: 1080)])
    func widescreen(container: CGSize) throws {
        let layout = try #require(TVBezelLayout(bezel: flatTube(), container: container, pictureAspect: Self.wide, seat: .back))
        #expect(layout.shape == .wide)
        #expect(abs(aspect(layout.screenFrame) - 16.0 / 9) < 0.01)
        #expect(abs(layout.pictureFrame.width - layout.screenFrame.width) < 0.5)
        #expect(abs(layout.pictureFrame.height - layout.screenFrame.height) < 1)
        #expect(CGRect(origin: .zero, size: container).contains(layout.screenFrame))
    }

    @Test("In landscape the wide tube is as tall as the 4:3 one, so the picture is larger")
    func widescreenIsLarger() throws {
        let bezel = try flatTube()
        let standard = try #require(TVBezelLayout(bezel: bezel, container: Self.phoneLandscape, pictureAspect: Self.standard, seat: .back))
        let wide = try #require(TVBezelLayout(bezel: bezel, container: Self.phoneLandscape, pictureAspect: Self.wide, seat: .back))
        #expect(abs(wide.screenFrame.height - standard.screenFrame.height) < 0.5)
        #expect(wide.pictureFrame.width > standard.screenFrame.width * 1.3)
    }

    @Test("A 4:3 picture keeps the 4:3 tube")
    func standardUnchanged() throws {
        let layout = try #require(TVBezelLayout(bezel: flatTube(), container: Self.phoneLandscape, pictureAspect: Self.standard, seat: .back))
        #expect(layout.shape == .standard)
        #expect(abs(aspect(layout.screenFrame) - 4.0 / 3) < 0.01)
    }

    @Test("Bubble 2000's wide portrait base clears the accessory shelf")
    func bubbleShelf() throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "org.provenance.bubble2000.monitor"))
        let artwork = try TVBezelArtwork(bezel: bezel, canvas: CGSize(width: 1440, height: 2600),
                                         shape: .wide, topInset: 180, shelf: true)
        let base = try #require(artwork.frame(ofNode: "base"))
        let shelf = try #require(artwork.shelfRect)
        #expect(base.maxY < shelf.minY)
    }

    @Test("Every bundled TV has both forms", arguments: TVBezelCatalog.bundled.map(\.id))
    func everyTV(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        #expect(bezel.drawsPortrait)
        for container in [Self.phone, Self.tablet] {
            let layout = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: Self.standard, seat: .back))
            #expect(layout.artworkFrame == CGRect(origin: .zero, size: container))
            #expect(layout.screenFrame.maxY < container.height * 0.6)
            #expect(abs(aspect(layout.screenFrame) - 4.0 / 3) < 0.01)
        }
        for container in [Self.phone, Self.phoneLandscape, CGSize(width: 1920, height: 1080)] {
            let layout = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: Self.wide, seat: .back))
            #expect(abs(aspect(layout.screenFrame) - 16.0 / 9) < 0.01)
            #expect(CGRect(origin: .zero, size: container).contains(layout.screenFrame))
        }
        // The landscape scene for a 4:3 picture is what it always was: the tube is centred.
        let landscape = try TVBezelArtwork(bezel: bezel)
        #expect(abs(landscape.tubeRect.midX - TVBezelArtwork.canvas.width / 2) < 0.5)
        #expect(abs(landscape.tubeAspect - 4.0 / 3) < 0.01)
    }

    /// The node of each TV whose top edge is the top of the set (`scripts/tv_bezel_forms.py`).
    static let topNodes = ["org.provenance.bubble2000.monitor": "case",
                           "flat-tube-tv": "cabinet", "studio-monitor": "body", "computer-monitor": "case",
                           "vga-monitor": "case", "dorm-tv": "cabinet", "living-room-tv": "cabinet",
                           "candy-cabinet": "header"]
    /// A phone with a Dynamic Island, and the same phone's window shortened for a clamshell controller.
    static let islandTop: CGFloat = 59
    static let shortWindow = CGSize(width: 430, height: 560)

    @Test("In portrait the set starts below the top safe-area inset", arguments: TVBezelCatalog.bundled.map(\.id))
    func portraitClearsSafeArea(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        let topNode = try #require(Self.topNodes[id])
        for container in [Self.phone, Self.shortWindow] {
            let layout = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: Self.standard,
                                                    seat: .back, safeAreaTop: Self.islandTop))
            let canvas = try #require(layout.canvas)
            let scale = container.width / canvas.width
            #expect(abs(layout.canvasTopInset * scale - Self.islandTop) < 0.01)
            // The room still covers the whole container; only the set moves.
            #expect(layout.artworkFrame == CGRect(origin: .zero, size: container))
            let artwork = try TVBezelArtwork(bezel: bezel, canvas: canvas, shape: layout.shape, topInset: layout.canvasTopInset)
            let top = try #require(artwork.frame(ofNode: topNode))
            #expect(top.minY * scale >= Self.islandTop)
            #expect(top.minY * scale < Self.islandTop + 8)
            #expect(layout.screenFrame.minY > Self.islandTop)
            #expect(close(layout.pictureFrame, layout.screenFrame))
        }
    }

    @Test("Without an inset a portrait TV is where it was", arguments: TVBezelCatalog.bundled.map(\.id))
    func portraitWithoutInset(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        let plain = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.standard, seat: .back))
        #expect(plain.canvasTopInset == 0)
        let canvas = try #require(plain.canvas)
        // The set hangs 60 canvas points from the top: its tube is 60 below its landscape place.
        let landscapeTube = try TVBezelArtwork(bezel: bezel).tubeRect
        #expect(abs(plain.screenFrame.minY * canvas.width / Self.phone.width - (landscapeTube.minY + 60)) < 0.5)
        // A small inset the set already clears changes nothing.
        let small = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.standard,
                                               seat: .back, safeAreaTop: 4))
        #expect(small.screenFrame == plain.screenFrame)
    }

    @Test("In landscape the inset is ignored")
    func landscapeIgnoresInset() throws {
        let bezel = try flatTube()
        let plain = try #require(TVBezelLayout(bezel: bezel, container: Self.phoneLandscape, pictureAspect: Self.standard, seat: .back))
        let inset = try #require(TVBezelLayout(bezel: bezel, container: Self.phoneLandscape, pictureAspect: Self.standard,
                                               seat: .back, safeAreaTop: Self.islandTop))
        #expect(inset == plain)
        #expect(inset.canvasTopInset == 0)
    }

    @Test("Dorm TV mounts its live memory unit in the shelf only when supplied")
    func memoryUnitPanel() throws {
        let folder = try #require(TVBezelCatalog.folderURL)
        let data = try Data(contentsOf: folder.appendingPathComponent("dorm-tv.skin.json"))
        let document = try Skin2Document.load(data: data)
        var environment = Skin2Environment(size: Skin2Size(width: 1080, height: 2200),
                                           orientation: .portrait, device: .tv, displayType: .standard,
                                           flags: [TVBezelArtwork.shelfFlag])
        #expect(Skin2Resolver.resolve(document, in: environment).panels.isEmpty)
        environment.capabilities.insert("picture.vmu.p1")
        let resolved = Skin2Resolver.resolve(document, in: environment)
        let mount = try #require(resolved.node(id: "memory-unit-mount"))
        let shelf = try #require(resolved.node(id: "console-shelf-screen"))
        #expect(mount.frame == shelf.frame)
        #expect(resolved.accessoryScreens.map { $0.node.source } == ["vmu.p1"])
        #expect(resolved.screens.count == 1)

        let live = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: .init(width: 0.35, height: 0.35))
        #expect(live.node(id: "memory-unit-mount")?.frame == shelf.frame)
        #expect(live.provided.pictures == ["vmu.p1"])
    }

    @Test("In portrait every TV has a shelf for the app's second screen, when asked for", arguments: TVBezelCatalog.bundled.map(\.id))
    func shelf(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        for (container, seat) in [(Self.phone, TVBezelSeat.back), (Self.phone, .front), (Self.shortWindow, .back), (Self.tablet, .middle)] {
            for picture in [Self.standard, Self.wide] {
                let layout = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: picture, seat: seat,
                                                        safeAreaTop: Self.islandTop, shelf: true))
                let shelf = try #require(layout.shelfFrame)
                // A VMU's screen is 3:2. It is whole on the screen, under the TV's own screen.
                #expect(abs(aspect(shelf) - 1.5) < 0.02)
                #expect(shelf.minX >= 0 && shelf.maxX <= container.width)
                #expect(shelf.minY > layout.screenFrame.maxY)
                // About 40% of a phone's width (less on a squarer screen): readable, and between the shoulder buttons.
                #expect(shelf.width >= container.width * 0.25 && shelf.width <= container.width * 0.45)
                #expect(abs(shelf.midX - container.width / 2) < 0.5)
                // Asking for the shelf moves nothing else.
                let plain = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: picture, seat: seat,
                                                       safeAreaTop: Self.islandTop))
                #expect(plain.shelfFrame == nil)
                #expect(plain.screenFrame == layout.screenFrame)
            }
        }
    }

    @Test("There is no shelf in landscape, nor for an image bezel: the app places its screen itself")
    func noShelf() throws {
        let landscape = try #require(TVBezelLayout(bezel: flatTube(), container: Self.phoneLandscape, pictureAspect: Self.standard,
                                                   seat: .back, shelf: true))
        #expect(landscape.shelfFrame == nil)
        let art = TVBezel.ImageArtwork(fileURL: URL(fileURLWithPath: "/nonexistent.png"), size: CGSize(width: 1920, height: 1080),
                                       screen: CGRect(x: 480, y: 180, width: 960, height: 720))
        let image = TVBezel(id: "file:test", name: "Test", preferredSystems: [], image: art, source: .imported, isListed: true)
        #expect(try #require(TVBezelLayout(bezel: image, container: Self.phone, pictureAspect: Self.standard, seat: .back,
                                           shelf: true)).shelfFrame == nil)
    }

    @Test("In portrait the picture has nearly the whole width of the screen", arguments: TVBezelCatalog.bundled.map(\.id))
    func portraitIsZoomedIn(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        var widths: [CGFloat] = []
        for seat in TVBezelSeat.allCases {
            let layout = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.standard, seat: seat))
            // Only a thin edge of the TV's frame shows beside the tube; it is centred and whole.
            #expect(layout.screenFrame.width >= Self.phone.width * 0.94)
            #expect(layout.screenFrame.minX > 0 && layout.screenFrame.maxX < Self.phone.width)
            #expect(abs(layout.screenFrame.midX - Self.phone.width / 2) < 0.5)
            widths.append(layout.screenFrame.width)
            // A wide picture still gets the wide tube at this zoom.
            let wide = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.wide, seat: seat))
            #expect(wide.shape == .wide)
        }
        // A closer seat is a larger picture.
        #expect(widths == widths.sorted())
    }

    @Test("An image bezel in portrait starts below the top safe-area inset")
    func imageBezelClearsSafeArea() throws {
        let art = TVBezel.ImageArtwork(fileURL: URL(fileURLWithPath: "/nonexistent.png"), size: CGSize(width: 1920, height: 1080),
                                       screen: CGRect(x: 480, y: 180, width: 960, height: 720))
        let bezel = TVBezel(id: "file:test", name: "Test", preferredSystems: [], image: art, source: .imported, isListed: true)
        // 8% of the short window is 45 points: less than the inset.
        let layout = try #require(TVBezelLayout(bezel: bezel, container: Self.shortWindow, pictureAspect: Self.standard,
                                                seat: .back, safeAreaTop: Self.islandTop))
        #expect(layout.artworkFrame.minY >= Self.islandTop)
        #expect(layout.canvasTopInset == 0)
    }

    @Test("An image bezel keeps its own shape, near the top of a portrait screen")
    func imageBezelInPortrait() throws {
        let art = TVBezel.ImageArtwork(fileURL: URL(fileURLWithPath: "/nonexistent.png"), size: CGSize(width: 1920, height: 1080),
                                       screen: CGRect(x: 480, y: 180, width: 960, height: 720))
        let bezel = TVBezel(id: "file:test", name: "Test", preferredSystems: [], image: art, source: .imported, isListed: true)
        let layout = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.wide, seat: .back))
        #expect(layout.shape == .standard)
        #expect(abs(layout.artworkFrame.minY - Self.phone.height * TVBezelLayout.portraitTopFraction) < 0.5)
        #expect(layout.artworkFrame.width == Self.phone.width)
        let landscape = try #require(TVBezelLayout(bezel: bezel, container: Self.phoneLandscape, pictureAspect: Self.wide, seat: .back))
        #expect(abs(landscape.artworkFrame.midY - Self.phoneLandscape.height / 2) < 0.5)
    }

    @Test("The artwork is drawn at the canvas's shape", arguments: [phone, phoneLandscape])
    func image(container: CGSize) throws {
        let bezel = try flatTube()
        let layout = try #require(TVBezelLayout(bezel: bezel, container: container, pictureAspect: Self.wide, seat: .back))
        let canvas = try #require(layout.canvas)
        let image = try #require(TVBezelPlainArtwork.image(for: bezel, maxPixel: 600, canvas: canvas, shape: layout.shape))
        #expect(max(image.width, image.height) <= 600)
        #expect(abs(CGFloat(image.width) / CGFloat(image.height) - canvas.width / canvas.height) < 0.01)
    }

    @Test("The tube can be left see-through, for artwork laid over the picture")
    func cutOutTube() throws {
        let bezel = try flatTube()
        let layout = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.standard, seat: .back))
        let canvas = try #require(layout.canvas)
        let image = try #require(TVBezelPlainArtwork.image(for: bezel, maxPixel: 600, canvas: canvas, cutsOutTube: true))
        let tube = try #require(TVBezelPlainArtwork.tubeRect(of: bezel, canvas: canvas))
        let scale = CGFloat(image.width) / canvas.width
        func alpha(x: CGFloat, y: CGFloat) throws -> UInt8 {
            let data = try #require(image.dataProvider?.data as Data?)
            return data[Int(y * scale) * image.bytesPerRow + Int(x * scale) * 4 + 3]
        }
        #expect(try alpha(x: tube.midX, y: tube.midY) == 0)
        #expect(try alpha(x: tube.midX, y: tube.maxY + 400) == 255)
    }

    @Test("The shader scene has the wide tube for a wide picture, under its own key")
    func shaderScene() throws {
        let bezel = try flatTube()
        let standardKey = TVBezelScene.key(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 480)
        let wideKey = TVBezelScene.key(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 480, shape: .wide)
        #expect(standardKey != wideKey)
        let scene = try #require(TVBezelScene.make(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 480,
                                                   key: wideKey, shape: .wide, hasPreset: { _ in true }))
        #expect(abs(scene.tubeRect.width / scene.tubeRect.height - 16.0 / 9) < 0.01)
        #expect(abs(scene.tubeRect.midX - TVBezelArtwork.canvas.width / 2) < 0.5)
    }

    @Test("The tube is whole on the display at every seat and landscape shape, wide picture or not",
          arguments: TVBezelCatalog.bundled.map(\.id), TVBezelSeat.allCases)
    func tubeStaysOnTheDisplay(id: String, seat: TVBezelSeat) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        let displays = [CGSize(width: 1024, height: 768), CGSize(width: 1500, height: 1000), CGSize(width: 1600, height: 1000),
                        CGSize(width: 1920, height: 1080), CGSize(width: 932, height: 430), CGSize(width: 2400, height: 1000)]
        for display in displays {
            for picture in [Self.standard, Self.wide] {
                let layout = try #require(TVBezelLayout(bezel: bezel, container: display, pictureAspect: picture, seat: seat))
                let bounds = CGRect(origin: .zero, size: display)
                #expect(bounds.contains(layout.screenFrame), "\(id) \(seat) \(display) \(picture)")
                #expect(layout.screenFrame.contains(layout.pictureFrame.insetBy(dx: 0.5, dy: 0.5)))
            }
        }
    }

    @Test("A 4:3 display from the front seat is too narrow for the wide tube: the TV keeps its 4:3 one")
    func wideTubeNeedsRoom() throws {
        let bezel = try flatTube()
        let display = CGSize(width: 1024, height: 768)
        let front = try #require(TVBezelLayout(bezel: bezel, container: display, pictureAspect: Self.wide, seat: .front))
        #expect(front.shape == .standard)
        #expect(abs(aspect(front.screenFrame) - 4.0 / 3) < 0.01)
        #expect(front.pictureFrame.height < front.screenFrame.height * 0.8)
        let back = try #require(TVBezelLayout(bezel: bezel, container: display, pictureAspect: Self.wide, seat: .back))
        #expect(back.shape == .wide)
        // The shader scene makes the same choice.
        let canvas = TVBezelCanvas.size(display: display, seat: .front)
        let scene = try #require(TVBezelScene.make(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 480,
                                                   key: "front", canvas: canvas, shape: .wide, hasPreset: { _ in true }))
        #expect(abs(scene.tubeRect.width / scene.tubeRect.height - 4.0 / 3) < 0.01)
    }
}

@Suite("TV forms: a portrait room under a clamshell controller")
struct TVBezelCoveredTests {
    /// An iPhone in portrait and what an 8BitDo FlipPad leaves of it.
    static let phone = CGSize(width: 393, height: 852)
    static let window = CGSize(width: 393, height: 298)
    static let obscured = phone.height - window.height
    static let safeAreaTop: CGFloat = 59
    static let picture = CGSize(width: 4, height: 3)

    static func layout(_ id: String, seat: TVBezelSeat, obscured: CGFloat = obscured) throws -> TVBezelLayout {
        let bezel = try #require(TVBezelCatalog.bundled.first { $0.id == id })
        return try #require(TVBezelLayout(bezel: bezel, container: window, pictureAspect: picture, seat: seat,
                                          safeAreaTop: safeAreaTop, bottomObscured: obscured))
    }

    @Test("The room is the whole display and runs on under the window", arguments: TVBezelCatalog.bundled.map(\.id))
    func roomIsTheDisplay(id: String) throws {
        let layout = try Self.layout(id, seat: .back)
        #expect(layout.artworkFrame.maxY == Self.phone.height)
        for seat in TVBezelSeat.allCases {
            // A closer seat lifts the room: its top goes off the screen, never its bottom.
            let frame = try Self.layout(id, seat: seat).artworkFrame
            #expect(frame.minY <= 0 && frame.minX == 0 && frame.width == Self.phone.width)
            #expect(abs(frame.maxY - Self.phone.height) < 0.5)
        }
        #expect(layout.artworkOverflow == Self.obscured)
        let canvas = try #require(layout.canvas)
        #expect(abs(canvas.width / canvas.height - Self.phone.width / Self.phone.height) < 0.001)
        let lifted = try Self.layout(id, seat: .front)
        let liftedCanvas = try #require(lifted.canvas)
        #expect(abs(liftedCanvas.width / liftedCanvas.height - lifted.artworkFrame.width / lifted.artworkFrame.height) < 0.001)
    }

    @Test("The picture stays above the cover and below the notch from every seat",
          arguments: TVBezelCatalog.bundled.map(\.id), TVBezelSeat.allCases)
    func pictureIsClear(id: String, seat: TVBezelSeat) throws {
        let layout = try Self.layout(id, seat: seat)
        #expect(layout.screenFrame.maxY <= Self.window.height + 0.5)
        #expect(layout.screenFrame.minY >= Self.safeAreaTop - 0.5)
        #expect(layout.screenFrame.minX >= -0.5 && layout.screenFrame.maxX <= Self.window.width + 0.5)
    }

    @Test("A closer seat draws a larger picture", arguments: TVBezelCatalog.bundled.map(\.id))
    func seatsDiffer(id: String) throws {
        let back = try Self.layout(id, seat: .back).screenFrame.width
        let middle = try Self.layout(id, seat: .middle).screenFrame.width
        let front = try Self.layout(id, seat: .front).screenFrame.width
        #expect(middle > back * 1.05)
        #expect(front > middle * 1.05)
    }

    @Test("With nothing covered the layout is what it was", arguments: TVBezelCatalog.bundled.map(\.id))
    func uncovered(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bundled.first { $0.id == id })
        let plain = TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.picture, seat: .middle,
                                  safeAreaTop: Self.safeAreaTop)
        let zero = TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.picture, seat: .middle,
                                 safeAreaTop: Self.safeAreaTop, bottomObscured: 0)
        #expect(plain == zero)
        #expect(zero?.artworkOverflow == 0)
    }

    @Test("A small cover leaves the seat's own zoom", arguments: TVBezelCatalog.bundled.map(\.id))
    func smallCover(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bundled.first { $0.id == id })
        let window = CGSize(width: 393, height: 722)
        let covered = try #require(TVBezelLayout(bezel: bezel, container: window, pictureAspect: Self.picture, seat: .front,
                                                 safeAreaTop: Self.safeAreaTop, bottomObscured: 130))
        let open = try #require(TVBezelLayout(bezel: bezel, container: Self.phone, pictureAspect: Self.picture, seat: .front,
                                              safeAreaTop: Self.safeAreaTop))
        #expect(covered.canvas?.width == open.canvas?.width)
        #expect(covered.screenFrame.size == open.screenFrame.size)
        #expect(covered.screenFrame.minY >= Self.safeAreaTop && covered.screenFrame.minY <= open.screenFrame.minY)
    }

    @Test("A shelf that would be behind the cover is not offered", arguments: TVBezelCatalog.bundled.map(\.id), TVBezelSeat.allCases)
    func shelfStaysClear(id: String, seat: TVBezelSeat) throws {
        let bezel = try #require(TVBezelCatalog.bundled.first { $0.id == id })
        let layout = try #require(TVBezelLayout(bezel: bezel, container: Self.window, pictureAspect: Self.picture, seat: seat,
                                                safeAreaTop: Self.safeAreaTop, shelf: true, bottomObscured: Self.obscured))
        if let shelf = layout.shelfFrame {
            #expect(CGRect(origin: .zero, size: Self.window).contains(shelf))
        }
    }

    @Test("Covers from a sliver to two thirds keep the picture clear on every phone",
          arguments: [CGSize(width: 375, height: 667), CGSize(width: 393, height: 852), CGSize(width: 440, height: 956)],
          [CGFloat(40), 150, 300, 440])
    func everyCover(phone: CGSize, cover: CGFloat) throws {
        let obscured = ControllerClearanceRules.inset(cover: cover, displayHeight: phone.height, isPortrait: true)
        let window = CGSize(width: phone.width, height: phone.height - obscured)
        let top: CGFloat = phone.height > 700 ? 59 : 20
        for bezel in TVBezelCatalog.bundled {
            for seat in TVBezelSeat.allCases {
              for picture in [Self.picture, CGSize(width: 16, height: 10), CGSize(width: 16, height: 9)] {
                let layout = try #require(TVBezelLayout(bezel: bezel, container: window, pictureAspect: picture, seat: seat,
                                                        safeAreaTop: top, bottomObscured: obscured))
                #expect(layout.artworkOverflow == obscured)
                #expect(layout.screenFrame.maxY <= window.height + 0.5, "\(bezel.id) \(seat)")
                #expect(layout.screenFrame.minY >= top - 0.5, "\(bezel.id) \(seat)")
                #expect(layout.screenFrame.minX >= -0.5 && layout.screenFrame.maxX <= window.width + 0.5)
                #expect(abs(layout.artworkFrame.maxY - phone.height) < 0.5)
                let canvas = try #require(layout.canvas)
                #expect(abs(canvas.width / canvas.height - layout.artworkFrame.width / layout.artworkFrame.height) < 0.002)
              }
            }
        }
    }
}
