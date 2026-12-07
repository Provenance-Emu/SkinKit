//
//  TVBezelRoomLightPasses.swift
//  SkinKitBezels
//
//  The sizes the room-light preset's passes should run at.
//

import CoreGraphics
import Foundation

/// The sizes the room-light preset's passes should run at, as plain data a host applies to its
/// shader runtime (with PVSlangRuntime, `Compiled.Shader.rescalingPasses`).
///
/// `TVBezelShader.ambientID` (`uborder-koko-ambi`) runs four passes before the one that draws the
/// scene, and sizes every one of them like the tube texture:
///
/// 0. a copy of the picture,
/// 1. `avglum_pass`, that copy again with the average brightness in alpha,
/// 2. `ambi_temporal_pass`, the light on the room: 28 samples of pass 1 for each pixel, into a
///    float target with a feedback copy,
/// 3. `OriginalFake`, the picture once more, for the last pass to draw inside the glass.
///
/// The preset expects passes 1 and 2 to read mipmaps (a level about 8 texels tall). A runtime that
/// allocates none makes every one of those samples a single texel of the full-size picture: the
/// cost of a pass the size of the tube for a glow with no detail, and a glow coloured by 28 points
/// that a filter's scanlines or mask can fall between.
///
/// Halving passes 0, 1 and 2 in turn does the averaging the mipmaps would have done (each half is
/// a 2x2 box) and leaves the light at an eighth of the tube each way. Pass 3 must then be the
/// tube's size again. A size relative to the pass before it would no longer be exact, so it is a
/// share of the viewport, and the host sizes its tube texture by the same arithmetic (`tubeSize`).
///
/// This is read from the preset's passes, not measured: a host should keep a way to run the preset
/// as it ships until the look and the frame time have been compared on a device.
@frozen public enum TVBezelRoomLightPasses {

    /// A pass's size, without naming a shader runtime's own type.
    public enum Scale: Equatable, Sendable {
        /// A multiple of the pass before it (of the source picture, for the first pass).
        case source(Double)
        /// A share of the viewport the scene is drawn into, for each axis.
        case viewport(width: Double, height: Double)
    }

    /// One pass to resize.
    public struct Pass: Equatable, Sendable {
        public let index: Int
        /// The alias the preset gives the pass, or `nil` when it has none. A host should refuse
        /// the whole plan when a pass is named otherwise: the preset is not the one this was read from.
        public let alias: String?
        public let scale: Scale
        /// Every texture the pass reads must be the original picture, because the passes before it
        /// are about to shrink.
        public let readsOnlyTheOriginal: Bool
    }

    public static let averageAlias = "avglum_pass"
    public static let lightAlias = "ambi_temporal_pass"
    public static let pictureAlias = "OriginalFake"

    /// How many passes the preset must have at least: the four here and the one that draws the scene.
    public static let minimumPassCount = 5

    /// The tube's size over the scene's, or `nil` when the scene has no area.
    public static func tubeOverScene(_ scene: TVBezelScene) -> CGSize? {
        guard scene.canvas.width > 0, scene.canvas.height > 0,
              scene.tubeRect.width > 0, scene.tubeRect.height > 0 else { return nil }
        return CGSize(width: scene.tubeRect.width / scene.canvas.width,
                      height: scene.tubeRect.height / scene.canvas.height)
    }

    /// The passes to resize for a tube that is `tubeOverScene` of the scene, or `nil` when that
    /// share is not within 0...1 on both axes. Every pass listed must currently be unscaled
    /// (the size of its source) for the plan to apply; the host checks that against its shader.
    public static func plan(tubeOverScene: CGSize) -> [Pass]? {
        guard tubeOverScene.width > 0, tubeOverScene.height > 0,
              tubeOverScene.width <= 1, tubeOverScene.height <= 1 else { return nil }
        return [
            Pass(index: 0, alias: nil, scale: .source(0.5), readsOnlyTheOriginal: false),
            Pass(index: 1, alias: averageAlias, scale: .source(0.5), readsOnlyTheOriginal: false),
            Pass(index: 2, alias: lightAlias, scale: .source(0.5), readsOnlyTheOriginal: false),
            Pass(index: 3, alias: pictureAlias,
                 scale: .viewport(width: Double(tubeOverScene.width), height: Double(tubeOverScene.height)),
                 readsOnlyTheOriginal: true),
        ]
    }

    /// The tube texture's size in a viewport of `viewport` pixels: the size a chain gives the
    /// picture pass (the product, rounded). Never empty.
    public static func tubeSize(viewport: CGSize, tubeOverScene: CGSize) -> (width: Int, height: Int) {
        (max(1, Int((viewport.width * tubeOverScene.width).rounded())),
         max(1, Int((viewport.height * tubeOverScene.height).rounded())))
    }
}
