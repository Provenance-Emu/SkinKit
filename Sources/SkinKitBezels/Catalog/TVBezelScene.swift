//
//  TVBezelScene.swift
//  SkinKitBezels
//
//  A TV made ready to draw: its preset, the values it runs with and its artwork.
//

import CoreGraphics
import Foundation

/// Everything a slang filter chain needs to draw one TV on one display.
///
/// The scene is drawn in two stages. The host prepares a tube-sized texture according to
/// `screenInput`; then the preset named here runs over the whole scene (`canvas`) with that
/// texture as its picture, `values` as its parameters and `borderPNG` as its `BORDER` texture.
/// The package runs no shader: the app's own chain does.
public struct TVBezelScene: Sendable, Equatable {
    /// Identifies this TV at this size, room light, glass and screen effect. A chain loaded for
    /// another key must reload its preset, parameters and artwork.
    public let key: String
    /// The canvas the scene is laid out on, in points: the scene's proportions.
    public let canvas: CGSize
    /// The tube in `canvas` points.
    public let tubeRect: CGRect
    /// The preset to run (`TVBezelShader.presetID(libraryPath:)`).
    public let presetID: String
    /// The preset's parameter values; a parameter not listed keeps its initial value.
    public let values: [String: Float]
    /// The cabinet and room as PNG data, for the preset's `TVBezelShader.borderTextureName`
    /// texture. `nil` for a standalone preset, which brings its own.
    public let borderPNG: Data?
    /// The frame the host should supply to the bezel preset.
    public let screenInput: TVBezelScreenInput

    public init(key: String, tubeRect: CGRect, presetID: String, values: [String: Float], borderPNG: Data?,
                canvas: CGSize = TVBezelArtwork.canvas) {
        self.init(key: key, tubeRect: tubeRect, presetID: presetID, values: values, borderPNG: borderPNG,
                  canvas: canvas, screenInput: .legacy)
    }

    init(key: String, tubeRect: CGRect, presetID: String, values: [String: Float], borderPNG: Data?,
                 canvas: CGSize, screenInput: TVBezelScreenInput) {
        self.key = key
        self.canvas = canvas
        self.tubeRect = tubeRect
        self.presetID = presetID
        self.values = values
        self.borderPNG = borderPNG
        self.screenInput = screenInput
    }

    /// The tube's width over its height: the shape the picture is fitted into.
    public var tubeAspect: CGSize { tubeRect.size }

    /// The key of `bezel` drawn `scenePixelWidth` pixels wide on `canvas`.
    public static func key(bezel: TVBezel, lightsRoom: Bool, flatGlass: Bool, scenePixelWidth: CGFloat,
                           canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                           topInset: CGFloat = 0) -> String {
        let base = "\(bezel.id)|\(Int(scenePixelWidth))|\(lightsRoom)|\(flatGlass)"
        return insetKey(layoutKey(base: base, bezel: bezel, canvas: canvas, shape: shape), bezel: bezel, topInset: topInset)
    }

    /// Includes the explicit screen effect in the scene's cache key.
    public static func key(bezel: TVBezel, screenEffect: TVBezelScreenEffect, roomLightPresetID: String? = nil, scenePixelWidth: CGFloat,
                           canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                           topInset: CGFloat = 0) -> String {
        let light = roomLightPresetID.map { "|light=\($0)" } ?? ""
        let base = "\(bezel.id)|\(Int(scenePixelWidth))|\(screenEffect.rawValue)\(light)"
        return insetKey(layoutKey(base: base, bezel: bezel, canvas: canvas, shape: shape), bezel: bezel, topInset: topInset)
    }

    /// Also accept legacy callers that pass their own base key into make.
    private static func insetKey(_ key: String, bezel: TVBezel, topInset: CGFloat) -> String {
        guard topInset > 0, bezel.presetID == nil else { return key }
        let suffix = "|inset=\(topInset)"
        return key.hasSuffix(suffix) ? key : key + suffix
    }

    private static func layoutKey(base: String, bezel: TVBezel, canvas: CGSize, shape: TVBezelPictureShape) -> String {
        // A standalone preset draws its own scene, so neither the canvas nor the picture's shape changes it.
        guard bezel.presetID == nil else { return base }
        let shaped = shape == .standard ? base : base + "|\(shape.rawValue)"
        guard canvas != TVBezelArtwork.canvas else { return shaped }
        return shaped + "|\(Int(canvas.width.rounded()))x\(Int(canvas.height.rounded()))"
    }

    /// Loads `bezel`'s artwork and draws it `scenePixelWidth` pixels wide. Slow: call it off
    /// the main thread. `nil` when the preset is not in the app's library or the artwork is bad.
    ///
    /// - Parameters:
    ///   - lightsRoom: use the preset that lights the room, falling back to the plain one
    ///     when the library does not have it.
    ///   - flatGlass: switch the glass's own curvature off.
    ///   - key: identifies this TV at this size (see `key(bezel:lightsRoom:flatGlass:scenePixelWidth:canvas:)`).
    ///   - canvas: the canvas to lay the TV out on (`TVBezelCanvas.size(display:seat:)`). A
    ///     standalone preset ignores it.
    ///   - topInset: Safe area in canvas points, as supplied by TVBezelLayout.
    ///   - shape: the picture's shape (`TVBezelPictureShape(aspect:)`). For a wide picture a
    ///     TV with a widescreen form has a 16:9 tube, where the canvas is wide enough for it
    ///     (`TVBezelPictureShape.fitting(bezel:canvas:)`).
    ///   - hasPreset: whether the app's shader library has a preset id.
    public static func make(bezel: TVBezel, lightsRoom: Bool, flatGlass: Bool, scenePixelWidth: CGFloat, key: String,
                            canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                            topInset: CGFloat = 0, hasPreset: (String) -> Bool = BezelEnvironment.current.hasShaderPreset) -> TVBezelScene? {
        let rendering = Rendering(roomLightPresetID: lightsRoom ? TVBezelShader.ambientID : nil, flatGlass: flatGlass, screenInput: .legacy)
        return make(bezel: bezel, scenePixelWidth: scenePixelWidth, key: key, canvas: canvas, shape: shape,
                    topInset: topInset, rendering: rendering, hasPreset: hasPreset)
    }

    /// Prepares a scene for an explicit screen effect. Use the `flatGlass` overload for automatic mode.
    /// Explicit modes use the bezel-only compositor for cabinet artwork. It preserves the frame
    /// and reflections. When room lighting is enabled, pass a host-provided ambient compositor ID
    /// that preserves the input frame without adding a screen effect. If absent, cabinet
    /// artwork uses the plain compositor. Standalone presets retain their own lighting.
    /// For standalone presets, `.builtin` keeps the full chain. The other modes use the checked
    /// artwork fallback, or return `nil` if the preset's artwork cannot be separated.
    public static func make(bezel: TVBezel, screenEffect: TVBezelScreenEffect, roomLightPresetID: String? = nil, scenePixelWidth: CGFloat, key: String,
                            canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                            topInset: CGFloat = 0, hasPreset: (String) -> Bool = BezelEnvironment.current.hasShaderPreset) -> TVBezelScene? {
        let rendering = Rendering(roomLightPresetID: roomLightPresetID, flatGlass: screenEffect != .builtin,
                                  screenInput: bezel.screenInput(for: screenEffect))
        return make(bezel: bezel, scenePixelWidth: scenePixelWidth, key: key, canvas: canvas, shape: shape,
                    topInset: topInset, rendering: rendering, hasPreset: hasPreset)
    }

    private struct Rendering {
        let roomLightPresetID: String?
        let flatGlass: Bool
        let screenInput: TVBezelScreenInput
    }

    private static func make(bezel: TVBezel, scenePixelWidth: CGFloat, key: String,
                             canvas: CGSize, shape: TVBezelPictureShape, topInset: CGFloat, rendering: Rendering,
                             hasPreset: (String) -> Bool) -> TVBezelScene? {
        if let presetID = bezel.presetID {
            let tubeHeightOverCanvasWidth: CGFloat = 0.378
            let scenePresetID: String
            let values: [String: Float]
            if rendering.flatGlass && rendering.screenInput != .legacy {
                guard var artworkValues = TVBezelCatalog.standaloneArtworkValues(for: presetID) else { return nil }
                artworkValues.merge(TVBezelShader.geometryValues(tubeAspect: 4.0 / 3.0,
                                                                 tubeHeightOverSceneWidth: tubeHeightOverCanvasWidth)) { _, geometry in geometry }
                artworkValues[TVBezelShader.glassCurvatureName] = 0
                scenePresetID = TVBezelShader.bezelOnlyID
                values = artworkValues
            } else {
                scenePresetID = presetID
                // Some compiled standalone chains retain shader defaults (50% zoom,
                // three thick bands) instead of the preset's 37.8% tube and slim rim.
                // Restore only the checked cabinets, leaving their screen passes intact.
                if var frame = TVBezelCatalog.standaloneArtworkValues(for: presetID) {
                    frame.merge(TVBezelShader.geometryValues(tubeAspect: 4.0 / 3.0,
                                                            tubeHeightOverSceneWidth: tubeHeightOverCanvasWidth)) { _, geometry in geometry }
                    values = frame
                } else {
                    values = [:]
                }
            }
            guard hasPreset(scenePresetID) else { return nil }
            // The standalone presets and their artwork fallback place a centred 4:3 tube at 37.8% of the scene width.
            let canvas = TVBezelArtwork.canvas
            let height = canvas.width * tubeHeightOverCanvasWidth
            let width = height * 4 / 3
            let tube = CGRect(x: (canvas.width - width) / 2, y: (canvas.height - height) / 2,
                              width: width, height: height)
            return TVBezelScene(key: key, tubeRect: tube, presetID: scenePresetID, values: values,
                                borderPNG: nil, canvas: canvas, screenInput: rendering.screenInput)
        }
        let ambient = rendering.roomLightPresetID.flatMap { hasPreset($0) ? $0 : nil }
        let presetID = ambient ?? TVBezelShader.bezelOnlyID
        guard hasPreset(presetID) else {
            BezelLog.error("TV bezels: the shader library has no \(presetID)")
            return nil
        }
        let artwork: TVBezelArtwork
        do {
            // A canvas too narrow for the wide tube keeps the 4:3 one.
            artwork = try TVBezelArtwork(bezel: bezel, canvas: canvas,
                                         shape: shape.fitting(bezel: bezel, canvas: canvas), topInset: topInset)
        } catch {
            BezelLog.error("TV bezels: artwork of '\(bezel.id)' is unusable: \(error)")
            return nil
        }
        guard let png = artwork.pngData(pixelWidth: scenePixelWidth) else {
            BezelLog.error("TV bezels: artwork of '\(bezel.id)' did not render at \(Int(scenePixelWidth)) px")
            return nil
        }
        var values = TVBezelShader.values(frame: bezel.frame, tubeAspect: artwork.tubeAspect,
                                          tubeHeightOverSceneWidth: artwork.tubeHeightOverCanvasWidth, lightsRoom: ambient == TVBezelShader.ambientID)
        // uBorder subtracts the frame offset after scaling into tube coordinates.
        // Portrait documents place the tube above center to leave space for controls.
        let tube = artwork.tubeRect
        values["fr_center_x"] = Float(100 * (tube.midX - canvas.width / 2) / tube.width)
        values["fr_center_y"] = Float(100 * (tube.midY - canvas.height / 2) / tube.height)
        if rendering.flatGlass {
            values[TVBezelShader.glassCurvatureName] = 0
        }
        if let id = bezel.reflectionSurface {
            guard let surface = artwork.reflectionValues(surfaceID: id, curved: values[TVBezelShader.glassCurvatureName] != 0) else {
                BezelLog.error("TV bezels: invalid reflection surface '\(id)' for '\(bezel.id)'")
                return nil
            }
            values.merge(surface) { _, resolved in resolved }
        }
        return TVBezelScene(key: insetKey(key, bezel: bezel, topInset: topInset), tubeRect: artwork.tubeRect, presetID: presetID, values: values, borderPNG: png,
                            canvas: canvas, screenInput: rendering.screenInput)
    }
}
