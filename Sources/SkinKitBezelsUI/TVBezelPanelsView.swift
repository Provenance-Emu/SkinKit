#if os(iOS) || os(tvOS)
import Foundation
import SkinKit2Core
import SkinKit2Render
import SkinKitBezels
import SkinKitUI
import SwiftUI

/// Connects the TV's accessory controls and screens to the game running in the host.
public struct TVBezelPanelConfiguration {
    public var content: TVBezelPanelContent?
    public var capabilities: Set<String>
    public var pictures: Skin2PictureStore?
    /// On iOS, opt into the panel's native input focus while the host routes hardware controls to the UI.
    /// tvOS always provides focus for display panel controls.
    public var focusControls: Bool
    public var onInput: (Skin2InputEvent) -> Void
    public var onReleaseAll: () -> Void
    /// Hide the host's fallback only while this report includes its delivered picture or live input.
    public var onProvidedChange: ((Skin2Provided) -> Void)?

    /// Leave `content` nil to use the built-in TV's document.
    public init(content: TVBezelPanelContent? = nil, capabilities: Set<String> = [], pictures: Skin2PictureStore? = nil,
                onInput: @escaping (Skin2InputEvent) -> Void = { _ in }, onReleaseAll: @escaping () -> Void = {},
                onProvidedChange: ((Skin2Provided) -> Void)? = nil, focusControls: Bool = false) {
        self.content = content
        self.capabilities = capabilities
        self.pictures = pictures
        self.focusControls = focusControls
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
    public init(bezel: TVBezel, layout: TVBezelLayout, configuration: TVBezelPanelConfiguration) {
        self.bezel = bezel
        self.layout = layout
        self.configuration = configuration
    }

    private struct MountID: Hashable {
        let identifier: String
        let isOverride: Bool
    }

    public var body: some View {
        TVBezelPanelLoader(bezel: bezel, preferred: configuration.content, mount: mounted)
    }

    func mounted(_ content: TVBezelPanelContent?) -> some View {
        let canvas = layout.canvas ?? bezel.image?.size ?? TVBezelArtwork.canvas
        let frame = layout.artworkFrame
        let canMount = content?.canMount == true && canvas.width > 0 && canvas.height > 0
            && frame.width > 0 && frame.height > 0
        return ZStack {
            if let content, canMount {
                let scale = Skin2Size(width: frame.width / canvas.width, height: frame.height / canvas.height)
                Skin2SkinView(
                    document: content.document, device: .tv, displayType: .standard, flags: flags,
                    asset: content.asset, onInput: configuration.onInput, onReleaseAll: configuration.onReleaseAll,
                    safeAreaOverride: Skin2Insets(top: max(0, layout.canvasTopInset), left: 0, bottom: 0, right: 0),
                    capabilities: configuration.capabilities, pictures: configuration.pictures,
                    skinIdentifier: content.document.identifier, onProvidedChange: configuration.onProvidedChange,
                    extendsIntoSafeArea: false, assetIdentity: content.assetIdentity, displayPanelsOnly: true,
                    focusPanelControls: configuration.focusControls, mountedScale: scale
                )
                .id(MountID(identifier: content.document.identifier, isOverride: configuration.content != nil))
                .frame(width: canvas.width, height: canvas.height)
                .scaleEffect(x: scale.width, y: scale.height)
                .position(x: frame.midX, y: frame.midY)
            }
        }
        .task(id: canMount) {
            guard !Task.isCancelled, !canMount else { return }
            configuration.onProvidedChange?(.none)
        }
    }

    private var flags: Set<String> {
        var flags: Set<String> = []
        if layout.shape == .wide { flags.insert(TVBezelPictureShape.wideFlag) }
        if layout.shelfFrame != nil { flags.insert(TVBezelArtwork.shelfFlag) }
        return flags
    }
}
/// Both the stage's shelf and the overlay use the same loaded panel content.
struct TVBezelPanelLoader<Content: View>: View {
    let bezel: TVBezel?
    let preferred: TVBezelPanelContent?
    let mount: (TVBezelPanelContent?) -> Content

    @State private var bundled: Loaded?

    private struct Loaded {
        let artwork: String
        let content: TVBezelPanelContent?
    }

    init(bezel: TVBezel?, preferred: TVBezelPanelContent?,
         @ViewBuilder mount: @escaping (TVBezelPanelContent?) -> Content) {
        self.bezel = bezel
        self.preferred = preferred
        self.mount = mount
    }

    var body: some View {
        let artwork = preferred == nil ? bezel?.artwork : nil
        let loaded = bundled?.artwork == artwork ? bundled?.content : nil
        mount(preferred ?? loaded)
            .task(id: artwork) {
                guard let bezel, let artwork, !artwork.isEmpty, bundled?.artwork != artwork else { return }
                let document = await Task.detached(priority: .userInitiated) {
                    try? TVBezelArtwork.document(for: bezel)
                }.value
                guard !Task.isCancelled else { return }
                let content = document.flatMap { $0.display == nil ? nil : TVBezelPanelContent(document: $0) }
                bundled = Loaded(artwork: artwork, content: content)
            }
    }
}
#endif
