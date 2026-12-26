//
//  TVBezelArtwork.swift
//  SkinKitBezels
//
//  A TV's cabinet and room, drawn from its format 2 skin document.
//

import CoreGraphics
import Foundation
import ImageIO
import SkinKit2Core
import SkinKit2Render
import UniformTypeIdentifiers

/// A TV's skin document resolved on a canvas (`TVBezelCanvas.size(display:seat:)`, or the
/// default 16:9 one).
///
/// The document's one screen node is the tube: its frame is the only statement of where the
/// picture goes and what shape it has. Display panels mount separately from the artwork.
public struct TVBezelArtwork {

    @frozen public enum ArtworkError: Error, Equatable {
        /// The document must have exactly one screen node (it has this many).
        case screenCount(Int)
        case emptyTube
    }

    /// The default canvas, in points: the format's `tv` layout, and what a 16:9 display gets
    /// from the back seat.
    public static let canvas = CGSize(width: 1920, height: 1080)

    /// The canvas this artwork was resolved on, in points.
    public let canvasSize: CGSize
    /// The tube in `canvasSize` points.
    public let tubeRect: CGRect
    private let resolution: Skin2Resolution

    /// The tube's width over its height.
    public var tubeAspect: CGFloat { tubeRect.width / tubeRect.height }
    /// The tube's height as a fraction of the canvas's.
    public var tubeHeightFraction: CGFloat { tubeRect.height / canvasSize.height }
    /// The tube's height as a fraction of the canvas's width: what the bezel presets size
    /// the tube by (`TVBezelShader.geometryValues(tubeAspect:tubeHeightOverSceneWidth:)`).
    public var tubeHeightOverCanvasWidth: CGFloat { tubeRect.height / canvasSize.width }

    /// - Parameters:
    ///   - data: the skin document (`skin.json` contents).
    ///   - canvas: the canvas to lay the document out on, in points. A canvas taller than it
    ///     is wide is laid out as `portrait` (`TVBezelCanvas.portraitSize(display:seat:)`).
    ///   - shape: the picture's shape. `wide` sets `TVBezelPictureShape.wideFlag`, which a
    ///     document with a widescreen form reads.
    ///   - topInset: what covers the top of the canvas (a notch, a Dynamic Island), in canvas
    ///     points (`TVBezelLayout.canvasTopInset`). A portrait form moves its set below it;
    ///     the room still reaches the top.
    ///   - shelf: draw the bay for a second screen the app owns (`shelfFlag`), where the
    ///     document has one for this canvas.
    public init(data: Data, canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                topInset: CGFloat = 0, shelf: Bool = false) throws {
        try self.init(document: Skin2Document.load(data: data), canvas: canvas, shape: shape, topInset: topInset, shelf: shelf)
    }

    private init(document: Skin2Document, canvas: CGSize, shape: TVBezelPictureShape, topInset: CGFloat, shelf: Bool) throws {
        let environment = Skin2Environment(size: .init(width: canvas.width, height: canvas.height),
                                           safeArea: Skin2Insets(top: max(0, topInset), left: 0, bottom: 0, right: 0),
                                           orientation: canvas.height > canvas.width ? .portrait : .landscape,
                                           device: .tv, displayType: .standard,
                                           flags: Set((shape == .wide ? [TVBezelPictureShape.wideFlag] : [])
                                               + (shelf ? [Self.shelfFlag] : [])))
        let resolution = Skin2Resolver.resolve(document, in: environment)
        let screens = resolution.screens
        guard screens.count == 1, let frame = screens.first?.frame else {
            throw ArtworkError.screenCount(screens.count)
        }
        guard frame.width > 0, frame.height > 0 else { throw ArtworkError.emptyTube }
        self.resolution = document.display == nil ? resolution : resolution.displayArtworkLayer()
        canvasSize = canvas
        tubeRect = CGRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
        shelfRect = shelf ? resolution.node(id: Self.shelfScreenNodeID).map {
            CGRect(x: $0.frame.x, y: $0.frame.y, width: $0.frame.width, height: $0.frame.height)
        } : nil
    }

    /// The flag a TV's document reads to draw its shelf: a bay for a small second screen the
    /// app owns, such as a Dreamcast VMU.
    public static let shelfFlag = "tv.shelf"
    /// The node whose frame is where that screen goes.
    static let shelfScreenNodeID = "console-shelf-screen"

    /// Where the app's second screen goes, in `canvasSize` points. `nil` when no shelf was
    /// asked for, or the document has none on this canvas (today: in landscape).
    public let shelfRect: CGRect?

    /// Where the visible node `id` sits on the canvas; `nil` when the document has none or it
    /// is hidden on this canvas.
    func frame(ofNode id: String) -> CGRect? {
        guard let frame = resolution.node(id: id)?.frame else { return nil }
        return CGRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
    }

    /// uBorder works in tube-relative coordinates. Its middle band extends from
    /// the glass to the outer contour, whose center can differ from the tube's.
    func reflectionValues(surfaceID: String, curved: Bool) -> [String: Float]? {
        guard let node = resolution.node(id: surfaceID), let shape = node.node.shape,
              shape.kind == .rect, shape.corners == nil, node.opacity > 0,
              let surface = frame(ofNode: surfaceID),
              surface.minX < tubeRect.minX, surface.maxX > tubeRect.maxX,
              surface.minY < tubeRect.minY, surface.maxY > tubeRect.maxY else { return nil }

        let width = surface.width / tubeRect.width
        let height = surface.height / tubeRect.height
        guard width <= 2, height <= 2 else { return nil }
        // A single normalized radius becomes elliptical in screen points.
        // Fit the short axis so the shader stays inside the vector corners.
        let short = min(surface.width, surface.height)
        let radius = shape.cornerRadius?.resolve(along: short, unit: resolution.unit) ?? 0
        let normalizedRadius = 2 * radius / min(tubeRect.width, tubeRect.height) / min(width, height)
        // uBorder returns the artwork wherever the outer mask is less than 1.
        // Its smoothstep reaches 1 one SMTH inside OUT_BZ (in [-1, 1] tube
        // coordinates). Keep that guard band outside the authored contour so
        // the middle reflection reaches the rim even on a thin bezel.
        let outerGuard: Float = 0.004
        return [
            "bz_inner_bezel_x": 0, "bz_inner_bezel_y": 0,
            "bz_outer_bezel_x": outerGuard, "bz_outer_bezel_y": outerGuard,
            "bz_middle_bezel_x": Float(width - 1), "bz_middle_bezel_y": Float(height - 1),
            "bz_center_x": Float(100 * (surface.midX - tubeRect.midX) / tubeRect.width),
            "bz_center_y": Float(100 * (surface.midY - tubeRect.midY) / tubeRect.height),
            "bz_radius": Float(max(0.005, min(1, normalizedRadius))),
            "bz_outer_curve": 0, "bz_inner_curve": curved ? 1 : 0,
            "bz_in_curve_radius": 0
        ]
    }

    /// The bundled artwork of `bezel`, laid out on `canvas`.
    public init(bezel: TVBezel, canvas: CGSize = TVBezelArtwork.canvas, shape: TVBezelPictureShape = .standard,
                topInset: CGFloat = 0, shelf: Bool = false) throws {
        try self.init(document: Self.document(for: bezel), canvas: canvas, shape: shape, topInset: topInset, shelf: shelf)
    }

    /// Loads the built-in TV document used by the static artwork and the live panel layer.
    public static func document(for bezel: TVBezel) throws -> Skin2Document {
        guard !bezel.artwork.isEmpty,
              let url = TVBezelCatalog.folderURL?.appendingPathComponent(bezel.artwork) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Skin2Document.load(data: Data(contentsOf: url))
    }

    /// The cabinet and room as an image `pixelWidth` pixels wide (the canvas scaled uniformly).
    public func image(pixelWidth: CGFloat) -> CGImage? {
        guard pixelWidth > 0 else { return nil }
        return Skin2Renderer.image(resolution, scale: pixelWidth / canvasSize.width)
    }

    /// The same as PNG data, the form a preset's texture is loaded from.
    public func pngData(pixelWidth: CGFloat) -> Data? {
        guard let image = image(pixelWidth: pixelWidth) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
