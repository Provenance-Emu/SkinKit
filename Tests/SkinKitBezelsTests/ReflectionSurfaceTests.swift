import CoreGraphics
import Foundation
import Testing
@testable import SkinKitBezels

@Suite("TV reflection surfaces")
struct ReflectionSurfaceTests {
    @Test("Front fits the actual rim and portrait follows the safe area", arguments: TVBezelCatalog.bundled.map(\.id))
    func liveFraming(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        let display = CGSize(width: 874, height: 402)
        let canvas = TVBezelCanvas.size(display: display, seat: .front)
        for shape in [TVBezelPictureShape.standard, .wide] {
            let frame = try #require(TVBezelPlainArtwork.frontFrame(of: bezel, canvas: canvas, shape: shape, display: display))
            let art = try TVBezelArtwork(bezel: bezel, canvas: canvas, shape: shape.fitting(bezel: bezel, canvas: canvas))
            let surface = try #require(art.frame(ofNode: bezel.reflectionSurface ?? ""))
            let actual = try #require(TVBezelLayout(bezel: bezel, container: display,
                                                     pictureAspect: shape == .wide ? CGSize(width: 16, height: 9) : CGSize(width: 4, height: 3),
                                                     seat: .front))
            #expect(actual.artworkFrame == frame)
            let scale = frame.height / canvas.height
            #expect(abs(actual.screenFrame.midY - (frame.minY + art.tubeRect.midY * scale)) < 0.001)
            #expect(abs(frame.minY + surface.minY * scale) < 0.001)
            #expect(abs(frame.minY + surface.maxY * scale - display.height) < 0.001)
        }
        let phone = CGSize(width: 402, height: 874)
        let layout = try #require(TVBezelLayout(bezel: bezel, container: phone, pictureAspect: CGSize(width: 4, height: 3),
                                               seat: .front, safeAreaTop: 62))
        let portrait = try #require(layout.canvas)
        let key = TVBezelScene.key(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 200,
                                    canvas: portrait, topInset: layout.canvasTopInset)
        #expect(key != TVBezelScene.key(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 200, canvas: portrait))
        #expect(TVBezelScene.key(bezel: bezel, screenEffect: .builtin, scenePixelWidth: 200, canvas: portrait) !=
                TVBezelScene.key(bezel: bezel, screenEffect: .builtin, scenePixelWidth: 200, canvas: portrait, topInset: layout.canvasTopInset))
        let scene = try #require(TVBezelScene.make(bezel: bezel, lightsRoom: false, flatGlass: false, scenePixelWidth: 200,
                                                   key: key, canvas: portrait, topInset: layout.canvasTopInset, hasPreset: { _ in true }))
        #expect(scene.key == key)
        let offset = try #require(scene.values["fr_center_y"])
        let center = portrait.height / 2 + CGFloat(offset) * scene.tubeRect.height / 100
        #expect(abs(center * phone.width / portrait.width - layout.screenFrame.midY) < 0.001)
        #expect(abs(offset) <= 200)
        #expect(scene.tubeRect.minY >= layout.canvasTopInset)
    }

    @Test("Shader bounds follow the resolved vector node", arguments: TVBezelCatalog.bundled.map(\.id))
    func alignment(id: String) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: id))
        let surfaceID = try #require(bezel.reflectionSurface)
        for seat in TVBezelSeat.allCases {
            for aspect in [4.0 / 3, 16.0 / 9, 932.0 / 430] {
                let canvas = CGSize(width: (seat.canvasHeight * aspect).rounded(), height: seat.canvasHeight)
                for shape in [TVBezelPictureShape.standard, .wide] {
                    let artwork = try TVBezelArtwork(bezel: bezel, canvas: canvas, shape: shape.fitting(bezel: bezel, canvas: canvas))
                    let surface = try #require(artwork.frame(ofNode: surfaceID))
                    let scene = try #require(TVBezelScene.make(bezel: bezel, lightsRoom: seat == .middle,
                                                              flatGlass: seat == .front, scenePixelWidth: 320,
                                                              key: id, canvas: canvas, shape: shape, hasPreset: { _ in true }))
                    let tube = scene.tubeRect
                    func value(_ key: String) throws -> CGFloat { CGFloat(try #require(scene.values[key])) }
                    // Invert the preset's [-1,1] coordinates, including its independent bezel origin.
                    let x = try tube.midX + tube.width * value("bz_center_x") / 100
                    let y = try tube.midY + tube.height * value("bz_center_y") / 100
                    let dx = try tube.width * (1 + value("bz_middle_bezel_x")) / 2
                    let dy = try tube.height * (1 + value("bz_middle_bezel_y")) / 2
                    #expect(abs(x - dx - surface.minX) < 0.001)
                    #expect(abs(x + dx - surface.maxX) < 0.001)
                    #expect(abs(y - dy - surface.minY) < 0.001)
                    #expect(abs(y + dy - surface.maxY) < 0.001)
                    // The fragment shader rejects area_out.y < 1. At the midpoint
                    // of each edge, RoundedRectVec reaches 1 at OUT_BZ - SMTH.
                    let smoothing: CGFloat = 0.004
                    let clipX = try dx + tube.width * (value("bz_outer_bezel_x") - smoothing) / 2
                    let clipY = try dy + tube.height * (value("bz_outer_bezel_y") - smoothing) / 2
                    #expect(abs(x - clipX - surface.minX) < 0.001)
                    #expect(abs(x + clipX - surface.maxX) < 0.001)
                    #expect(abs(y - clipY - surface.minY) < 0.001)
                    #expect(abs(y + clipY - surface.maxY) < 0.001)
                    #expect(scene.values["bz_inner_curve"] == scene.values["h_curvature"])
                    #expect(scene.values["bz_outer_curve"] == 0)
                    #expect(scene.values["bz_radius"] != nil)
                }
            }
        }
    }

    @Test("A missing or invalid surface cannot draw a guessed reflection")
    func invalidSurface() throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "studio-monitor"))
        let artwork = try TVBezelArtwork(bezel: bezel)
        for id in ["missing", "tube", "knob", "label"] {
            #expect(artwork.reflectionValues(surfaceID: id, curved: true) == nil)
        }
    }
}

@Suite("Bezel processing")
struct BezelProcessingTests {
    @Test("Turning reflections off preserves glass, room light and screen input")
    func reflections() throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "dorm-tv"))
        let scene = try #require(TVBezelScene.make(bezel: bezel, screenEffect: .builtin,
                                                   roomLightPresetID: "ambient", scenePixelWidth: 320,
                                                   key: "original", hasPreset: { _ in true }))
        let muted = scene.applying(disabledEffects: [.reflections])
        #expect(muted.key != scene.key)
        #expect(muted.values["bz_ref_str"] == 0)
        #expect(muted.screenInput == scene.screenInput)
        #expect(muted.presetID == scene.presetID)
        #expect(muted.borderPNG == scene.borderPNG)
        #expect(muted.tubeRect == scene.tubeRect)
        #expect(muted.values["h_curvature"] == scene.values["h_curvature"])
        #expect(scene.applying(disabledEffects: []) == scene)
    }

    @Test("Only active passes on the live backend are reported")
    func status() {
        let idle = BezelProcessingStatus(renderer: .none, supported: [.blur], active: [.blur], preset: "stale")
        #expect(idle.active.isEmpty)
        #expect(idle.preset == nil)
        let builtIn = BezelProcessingStatus(renderer: .builtIn, supported: [.bloom], active: [.scanlines, .bloom])
        #expect(builtIn.active == [.bloom])
    }
}

@Test("Only parameters with a known neutral value opt into individual switches")
func effectParameters() {
    #expect(BezelEffect(zeroStrengthParameter: "bloomAmount") == .bloom)
    #expect(BezelEffect(zeroStrengthParameter: "GRID_STRENGTH") == .lcd)
    #expect(BezelEffect(zeroStrengthParameter: "SCANLINE_STRENGTH_MIN") == .scanlines)
    #expect(BezelEffect(zeroStrengthParameter: "BLURSCALEX") == .blur)
    #expect(BezelEffect(zeroStrengthParameter: "hardBloomScan") == nil)
    #expect(BezelEffect(zeroStrengthParameter: "SCANLINE_SIZE_MIN") == nil)
}

@Test("Disabled effects use the host suite and prefix")
func isolatedEffectStorage() throws {
    let suite = "BezelEffectTests-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = UserDefaultsBezelSettings(defaults: defaults, prefix: "first.")
    first.disabledBezelEffects = [.lcd, .blur]
    #expect(UserDefaultsBezelSettings(defaults: defaults, prefix: "first.").disabledBezelEffects == [.lcd, .blur])
    #expect(UserDefaultsBezelSettings(defaults: defaults, prefix: "second.").disabledBezelEffects.isEmpty)
}
