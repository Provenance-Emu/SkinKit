//
//  TVBezelArtworkView.swift
//  SkinKitBezelsUI
//
//  A TV shown as a plain image around the game picture, with no shader.
//

#if os(iOS) || os(tvOS)
import SkinKit2Core
import SkinKitBezels
import SwiftUI

/// A TV's artwork fitted into the space it is given: a built-in TV's cabinet and room with a
/// black tube, or an image bezel. It draws nothing until the artwork has loaded, off the main
/// thread, and nothing for a shader-only TV.
///
/// Where it goes relative to the game picture is `TVBezelLayout.placement`: a built-in TV
/// behind the picture, an image bezel above it. `TVBezelStage` does both.
public struct TVBezelArtworkView: View {
    let bezel: TVBezel
    /// The canvas a built-in TV is laid out on (`TVBezelLayout.canvas`); `nil` is the fixed 16:9 one.
    var canvas: CGSize?
    /// The picture's shape a built-in TV is laid out for (`TVBezelLayout.shape`).
    var shape: TVBezelPictureShape
    /// What covers the top of a portrait canvas (`TVBezelLayout.canvasTopInset`).
    var topInset: CGFloat
    /// Draw the TV's shelf for the app's second screen (`TVBezelLayout.shelfFrame`).
    var shelf = false
    /// Called on the main actor when the artwork is on screen, or could not be read.
    var onLoad: (@MainActor (Bool) -> Void)?

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    public init(bezel: TVBezel, canvas: CGSize? = nil, shape: TVBezelPictureShape = .standard,
                topInset: CGFloat = 0, onLoad: (@MainActor (Bool) -> Void)? = nil) {
        self.bezel = bezel
        self.canvas = canvas
        self.shape = shape
        self.topInset = topInset
        self.onLoad = onLoad
    }

    /// The artwork exactly as `layout` placed it: its canvas, picture shape, top inset and
    /// shelf. Prefer this to passing them one by one.
    public init(bezel: TVBezel, layout: TVBezelLayout, onLoad: (@MainActor (Bool) -> Void)? = nil) {
        self.init(bezel: bezel, canvas: layout.canvas, shape: layout.shape, topInset: layout.canvasTopInset, onLoad: onLoad)
        shelf = layout.shelfFrame != nil
    }

    public var body: some View {
        GeometryReader { geometry in
            let maxPixel = (max(geometry.size.width, geometry.size.height) * displayScale).rounded()
            let canvas = canvas ?? TVBezelArtwork.canvas
            let key = "\(bezel.id)|\(Int(maxPixel))|\(canvas.width)x\(canvas.height)|\(shape.rawValue)|\(topInset)|\(shelf)"
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .task(id: key) {
                guard maxPixel >= 1 else { return }
                let bezel = bezel
                let shape = shape
                let topInset = topInset
                let shelf = shelf
                let loaded = await TVBezelArtworkImages.shared.image(key: key) {
                    TVBezelPlainArtwork.image(for: bezel, maxPixel: maxPixel, canvas: canvas, shape: shape, topInset: topInset,
                                              shelf: shelf)
                }
                guard !Task.isCancelled else { return }
                image = loaded
                onLoad?(loaded != nil)
            }
        }
        // The caller sizes and places this view (`TVBezelLayout.artworkFrame`), often partly
        // under a safe area: the Mac title bar, a notch. Fit the art to that whole frame, as
        // the layout did, not to the part of it outside the safe area: a Mac window's title
        // bar made the TV shorter than its frame, and the picture ran past its screen.
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The artwork images on screen now, so two views of one TV (the app's, and the one that
/// carries its room on under a clamshell controller) draw it once and hold one image.
@MainActor
final class TVBezelArtworkImages {
    static let shared = TVBezelArtworkImages()

    private var rendering: [String: Task<CGImage?, Never>] = [:]
    private let drawn = NSCache<NSString, CGImage>()

    private init() {
        // A phone's room is tens of megabytes: the one on screen and the one before it.
        drawn.countLimit = 2
    }

    /// The image for `key`, drawn off the main thread by `render` unless it is already
    /// drawn or being drawn. A failed render is not remembered.
    func image(key: String, render: @escaping @Sendable () -> CGImage?) async -> CGImage? {
        if let image = drawn.object(forKey: key as NSString) { return image }
        if let task = rendering[key] { return await task.value }
        let task = Task.detached(priority: .userInitiated) { render() }
        rendering[key] = task
        let image = await task.value
        rendering[key] = nil
        if let image { drawn.setObject(image, forKey: key as NSString) }
        return image
    }
}

/// The game picture inside a TV, drawn without a shader: the artwork fills the space and the
/// picture is handed the frame of the TV's screen.
///
/// With no TV, or one that cannot be laid out, `picture` gets `nil` and the app lays the
/// picture out as it always does.
///
///     TVBezelStage(bezel: bezel, pictureAspect: CGSize(width: 4, height: 3)) { frame in
///         GameSurface().frame(width: frame?.width, height: frame?.height)
///     }
public struct TVBezelStage<Picture: View>: View {
    let bezel: TVBezel?
    let pictureAspect: CGSize
    let seat: TVBezelSeat?
    let safeAreaTop: CGFloat
    let bottomObscured: CGFloat
    let panels: TVBezelPanelConfiguration
    let picture: (CGRect?) -> Picture

    @State private var shelfEligibility = TVBezelShelfEligibilityCache()

    /// - Parameters:
    ///   - pictureAspect: the game picture's shape (only the ratio matters).
    ///   - seat: where the player sits; with one, a built-in TV's room is drawn for this
    ///     space's shape and fills it (see `TVBezelLayout`).
    ///   - safeAreaTop: how much of the top of this space is covered (a notch, a Dynamic
    ///     Island) when the stage ignores the safe area; see `TVBezelLayout`.
    ///   - bottomObscured: how much of the display under this space a clamshell controller
    ///     covers, when the stage is the whole window (`ControllerClearance.coveredHeight`);
    ///     see `TVBezelLayout`. The TV's room is then carried on under the window.
    ///   - panels: the host's accessory controls and pictures for this TV.
    ///   - picture: the game picture, sized by the caller to the frame it is given. The stage
    ///     positions it; with `nil` it is centred in the whole space.
    public init(bezel: TVBezel?, pictureAspect: CGSize, seat: TVBezelSeat? = nil, safeAreaTop: CGFloat = 0,
                bottomObscured: CGFloat = 0, panels: TVBezelPanelConfiguration = .init(),
                @ViewBuilder picture: @escaping (CGRect?) -> Picture) {
        self.bottomObscured = bottomObscured
        self.bezel = bezel
        self.pictureAspect = pictureAspect
        self.seat = seat
        self.safeAreaTop = safeAreaTop
        self.panels = panels
        self.picture = picture
    }

    public var body: some View {
        TVBezelPanelLoader(bezel: bezel, preferred: panels.content) { content in
            GeometryReader { geometry in
                let layout = bezel.flatMap { stageLayout(for: $0, in: geometry.size, content: content) }
                ZStack {
                    Color.black
                    if let bezel, let layout {
                        // The artwork goes where the layout put it: in a portrait space that is
                        // near the top, not the centre an aspect-fit of the whole space gives.
                        if layout.placement == .behindPicture { artwork(bezel, layout: layout) }
                        picture(layout.pictureFrame)
                            .position(x: layout.pictureFrame.midX, y: layout.pictureFrame.midY)
                        if layout.placement == .abovePicture { artwork(bezel, layout: layout) }
                        TVBezelPanelsView(bezel: bezel, layout: layout, configuration: panels).mounted(content)
                    } else {
                        picture(nil)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                #if os(iOS)
                .controllerClearanceArtwork(bezel: bezel, layout: layout)
                #endif
            }
        }
    }

    private func stageLayout(for bezel: TVBezel, in container: CGSize, content: TVBezelPanelContent?) -> TVBezelLayout? {
        func layout(shelf: Bool) -> TVBezelLayout? {
            TVBezelLayout(bezel: bezel, container: container, pictureAspect: pictureAspect, seat: seat,
                          safeAreaTop: safeAreaTop, shelf: shelf, bottomObscured: bottomObscured)
        }
        if let content, content.canMount, panels.capabilities.contains(Skin2Capabilities.picture("vmu.p1")),
           let candidate = layout(shelf: true), content.providesVMUShelf(in: candidate, capabilities: panels.capabilities, cache: shelfEligibility) {
            return candidate
        }
        return layout(shelf: false)
    }

    private func artwork(_ bezel: TVBezel, layout: TVBezelLayout) -> some View {
        TVBezelArtworkView(bezel: bezel, layout: layout)
            .frame(width: layout.artworkFrame.width, height: layout.artworkFrame.height)
            .position(x: layout.artworkFrame.midX, y: layout.artworkFrame.midY)
    }
}
#endif
