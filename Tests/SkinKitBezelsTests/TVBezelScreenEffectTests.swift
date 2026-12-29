import CoreGraphics
import Foundation
import Testing
@testable import SkinKitBezels

@Suite("TVBezelScreenEffect")
struct TVBezelScreenEffectTests {
    @Test("Screen effects select the input and glass while keeping the room and cabinet")
    func screenEffectsKeepArtwork() throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "studio-monitor"))
        let look = try #require(bezel.look)
        func legacyScene(flatGlass: Bool) throws -> TVBezelScene {
            let key = TVBezelScene.key(bezel: bezel, lightsRoom: true, flatGlass: flatGlass,
                                       scenePixelWidth: 320)
            return try #require(TVBezelScene.make(bezel: bezel, lightsRoom: true, flatGlass: flatGlass,
                                                 scenePixelWidth: 320, key: key) { _ in true })
        }
        func scene(_ effect: TVBezelScreenEffect) throws -> TVBezelScene {
            let key = TVBezelScene.key(bezel: bezel, screenEffect: effect, scenePixelWidth: 320)
            return try #require(TVBezelScene.make(bezel: bezel, screenEffect: effect, scenePixelWidth: 320,
                                                 key: key) { $0 == TVBezelShader.bezelOnlyID })
        }

        let legacy = try legacyScene(flatGlass: false)
        let legacyFlat = try legacyScene(flatGlass: true)
        let none = try scene(.none)
        let builtin = try scene(.builtin)
        let passthrough = try scene(.passthrough)

        #expect(legacy.screenInput == .legacy)
        #expect(legacyFlat.screenInput == .legacy)
        #expect(legacy.presetID == TVBezelShader.ambientID)
        #expect(legacyFlat.presetID == TVBezelShader.ambientID)
        #expect(legacyFlat.values[TVBezelShader.glassCurvatureName] == 0)
        #expect(none.screenInput == .unfiltered)
        #expect(builtin.screenInput == .builtin(look))
        #expect(passthrough.screenInput == .hostFiltered)
        #expect(none.values[TVBezelShader.glassCurvatureName] == 0)
        #expect(passthrough.values[TVBezelShader.glassCurvatureName] == 0)
        let originalCurvature = try #require(legacy.values[TVBezelShader.glassCurvatureName])
        #expect(originalCurvature != 0)
        #expect(builtin.values[TVBezelShader.glassCurvatureName] == originalCurvature)
        #expect(Set([legacy.key, legacyFlat.key, none.key, builtin.key, passthrough.key]).count == 5)

        let originalArtwork = try #require(legacy.borderPNG)
        for explicit in [none, builtin, passthrough] {
            #expect(explicit.presetID == TVBezelShader.bezelOnlyID)
            #expect(explicit.tubeRect == legacy.tubeRect)
            #expect(explicit.borderPNG == originalArtwork)
        }
    }

    @Test("An available ambient compositor preserves the explicit frame input", arguments: TVBezelScreenEffect.allCases)
    func explicitRoomLight(_ effect: TVBezelScreenEffect) throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "studio-monitor"))
        let ambient = "slang:bezel/uborder/preset_tools/icube-uborder-room-light"
        let offKey = TVBezelScene.key(bezel: bezel, screenEffect: effect, scenePixelWidth: 320)
        let onKey = TVBezelScene.key(bezel: bezel, screenEffect: effect, roomLightPresetID: ambient, scenePixelWidth: 320)
        #expect(offKey != onKey)
        for available in [true, false] {
            let scene = try #require(TVBezelScene.make(bezel: bezel, screenEffect: effect, roomLightPresetID: ambient,
                                                      scenePixelWidth: 320, key: onKey) {
                $0 == TVBezelShader.bezelOnlyID || (available && $0 == ambient)
            })
            #expect(scene.presetID == (available ? ambient : TVBezelShader.bezelOnlyID))
            #expect(scene.screenInput == bezel.screenInput(for: effect))
            #expect(scene.borderPNG != nil)
        }
    }

    @Test("Artwork-only bezels can select raw or host-filtered video without a shader scene")
    func imageBezelScreenInput() {
        let image = TVBezel.ImageArtwork(fileURL: URL(fileURLWithPath: "/bezel.png"), size: .zero, screen: .zero)
        let bezel = TVBezel(id: "image", name: "Image bezel", preferredSystems: [],
                            image: image, source: .imported, isListed: true)
        #expect(bezel.screenInput(for: .none) == .unfiltered)
        #expect(bezel.screenInput(for: .builtin) == .unfiltered)
        #expect(bezel.screenInput(for: .passthrough) == .hostFiltered)
    }

    @Test("Checked standalone presets keep their textures without running their baked effects", arguments: [
        "uborder-bezel-reflections",
        "uborder-koko-ambi",
        "base_presets/uborder-bezel-reflections/crt/crt-geom",
        "base_presets/uborder-bezel-reflections/crt/phosphor-persistence",
        "base_presets/uborder-bezel-reflections/vector/uborder-bezel-reflections-vector",
        "base_presets/uborder-koko-ambi/crt/crt-geom"
    ])
    func standaloneScreenInput(path: String) throws {
        let presetID = TVBezelShader.presetID(libraryPath: "bezel/uborder/\(path)")
        let bezel = TVBezel(presetID: presetID, name: "Standalone")
        let legacy = try #require(TVBezelScene.make(bezel: bezel, lightsRoom: false, flatGlass: true,
                                                   scenePixelWidth: 320, key: "legacy") { $0 == presetID })
        #expect(legacy.screenInput == .legacy)
        #expect(legacy.presetID == presetID)
        #expect(legacy.values["fr_zoom"] == 37.8)
        #expect(legacy.values["bz_inner_bezel_y"] == 0)
        #expect(legacy.values["bz_middle_bezel_y"] == 0.037)
        #expect(legacy.values["h_curvature"] == nil)

        func scene(_ effect: TVBezelScreenEffect, hasPreset: (String) -> Bool) -> TVBezelScene? {
            let key = TVBezelScene.key(bezel: bezel, screenEffect: effect, scenePixelWidth: 320)
            return TVBezelScene.make(bezel: bezel, screenEffect: effect, scenePixelWidth: 320,
                                     key: key, hasPreset: hasPreset)
        }
        let builtin = try #require(scene(.builtin) { $0 == presetID })
        #expect(builtin.screenInput == .unfiltered)
        #expect(builtin.presetID == presetID)
        #expect(builtin.values == legacy.values)
        for effect in [TVBezelScreenEffect.none, .passthrough] {
            let fallback = try #require(scene(effect) { $0 == TVBezelShader.bezelOnlyID })
            #expect(fallback.screenInput == (effect == .none ? .unfiltered : .hostFiltered))
            #expect(fallback.presetID == TVBezelShader.bezelOnlyID)
            #expect(fallback.values[TVBezelShader.glassCurvatureName] == 0)
            #expect(fallback.values["fr_zoom"] == 37.8)
            #expect(fallback.values["bz_middle_bezel_x"] == 0.06)
            #expect(fallback.values["bz_red"] == 50)
            #expect(fallback.borderPNG == nil)
            #expect(fallback.tubeRect == legacy.tubeRect)
            if path.hasSuffix("-vector") {
                #expect(fallback.values["bz_shine_enable"] == 0)
                #expect(fallback.values["bz_ambient_enable"] == 0)
            }
            if path == "uborder-bezel-reflections" || path == "uborder-koko-ambi" {
                #expect(fallback.values["bz_shine"] == 0.1)
                #expect(fallback.values["bz_ambient"] == 0.1)
            }
            #expect(scene(effect) { $0 == presetID } == nil)
        }
    }

    @Test("An unknown standalone preset cannot promise unfiltered artwork")
    func unknownStandalonePreset() {
        let preset = TVBezel(presetID: "slang:unknown", name: "Unknown")
        for effect in [TVBezelScreenEffect.none, .passthrough] {
            #expect(TVBezelScene.make(bezel: preset, screenEffect: effect, scenePixelWidth: 320,
                                      key: effect.rawValue) { _ in true } == nil)
        }
    }
}
