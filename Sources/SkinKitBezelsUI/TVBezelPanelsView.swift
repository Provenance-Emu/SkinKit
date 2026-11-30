#if os(iOS) || os(tvOS)
import Foundation
import SkinKit2Core
import SkinKit2Render
import SkinKitBezels
import SkinKitUI
import SwiftUI

/// Format 2 panel content supplied separately from a TV's static artwork.
/// An image TV's host can supply a document laid out in the artwork's pixel coordinates.
public struct TVBezelPanelContent: Sendable {
    public let document: Skin2Document
    public let asset: (@Sendable (String) -> Data?)?
    public let assetIdentity: String?

    public init(document: Skin2Document, asset: (@Sendable (String) -> Data?)? = nil, assetIdentity: String? = nil) {
        self.document = document
        self.asset = asset
        self.assetIdentity = assetIdentity
    }
}

/// Connects the TV's accessory controls and screens to the game running in the host.
public struct TVBezelPanelConfiguration {
    public var content: TVBezelPanelContent?
    public var capabilities: Set<String>
    public var pictures: Skin2PictureStore?
    public var onInput: (Skin2InputEvent) -> Void
    public var onReleaseAll: () -> Void
    /// Hide the host's fallback only while this report includes its delivered picture or live input.
    public var onProvidedChange: ((Skin2Provided) -> Void)?

    /// Leave `content` nil to use the built-in TV's document.
    public init(content: TVBezelPanelContent? = nil, capabilities: Set<String> = [], pictures: Skin2PictureStore? = nil,
                onInput: @escaping (Skin2InputEvent) -> Void = { _ in }, onReleaseAll: @escaping () -> Void = {},
                onProvidedChange: ((Skin2Provided) -> Void)? = nil) {
        self.content = content
        self.capabilities = capabilities
        self.pictures = pictures
        self.onInput = onInput
        self.onReleaseAll = onReleaseAll
        self.onProvidedChange = onProvidedChange
    }
}

/// Mounts a TV's live panels at the exact frame used by its artwork. Insert above the game
/// picture and cabinet in the same container that produced `layout`.
public struct TVBezelPanelsView: View {
    private let bezel: TVBezel
    private let layout: TVBezelLayout
    private let configuration: TVBezelPanelConfiguration
    @State private var bundled: Loaded?

    private struct Loaded {
        let artwork: String
        let content: TVBezelPanelContent
    }

    public init(bezel: TVBezel, layout: TVBezelLayout, configuration: TVBezelPanelConfiguration) {
        self.bezel = bezel
        self.layout = layout
        self.configuration = configuration
    }

    public var body: some View {
        let content = configuration.content ?? (bundled?.artwork == bezel.artwork ? bundled?.content : nil)
        let canvas = layout.canvas ?? bezel.image?.size ?? TVBezelArtwork.canvas
        let frame = layout.artworkFrame
        ZStack {
            if let content, content.document.display != nil, canvas.width > 0, canvas.height > 0 {
                Skin2SkinView(
                    document: content.document, device: .tv, displayType: .standard, flags: flags,
                    asset: content.asset, onInput: configuration.onInput, onReleaseAll: configuration.onReleaseAll,
                    safeAreaOverride: Skin2Insets(top: layout.canvasTopInset, left: 0, bottom: 0, right: 0),
                    capabilities: configuration.capabilities, pictures: configuration.pictures,
                    skinIdentifier: content.document.identifier, onProvidedChange: configuration.onProvidedChange,
                    extendsIntoSafeArea: false, assetIdentity: content.assetIdentity, displayPanelsOnly: true
                )
                .id(content.document.identifier)
                .frame(width: canvas.width, height: canvas.height)
                .scaleEffect(x: frame.width / canvas.width, y: frame.height / canvas.height)
                .position(x: frame.midX, y: frame.midY)
            }
        }
        .task(id: configuration.content == nil ? bezel.artwork : "") {
            guard configuration.content == nil, !bezel.artwork.isEmpty,
                  bundled?.artwork != bezel.artwork else { return }
            let bezel = bezel
            let document = await Task.detached(priority: .userInitiated) {
                try? TVBezelArtwork.document(for: bezel)
            }.value
            guard !Task.isCancelled, let document, document.display != nil else { return }
            bundled = Loaded(artwork: bezel.artwork, content: TVBezelPanelContent(document: document))
        }
    }

    private var flags: Set<String> {
        var flags: Set<String> = []
        if layout.shape == .wide { flags.insert(TVBezelPictureShape.wideFlag) }
        if layout.shelfFrame != nil { flags.insert(TVBezelArtwork.shelfFlag) }
        return flags
    }
}
#endif
