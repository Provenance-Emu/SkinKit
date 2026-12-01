import Foundation
import SkinKit2Core
import SkinKit2Render
import SkinKitBezels

/// Format 2 panel content supplied separately from a TV's static artwork.
/// An image TV's host can supply a document laid out in the artwork's pixel coordinates.
public struct TVBezelPanelContent: Sendable {
    public let document: Skin2Document
    public let asset: (@Sendable (String) -> Data?)?
    public let assetIdentity: String?

    /// Supply a stable identity for a revision of custom assets to reuse its render cache.
    public init(document: Skin2Document, asset: (@Sendable (String) -> Data?)? = nil, assetIdentity: String? = nil) {
        self.document = document
        self.asset = asset
        self.assetIdentity = assetIdentity ?? (asset == nil ? nil : UUID().uuidString)
    }

    func providesVMUShelf(in layout: TVBezelLayout, capabilities: Set<String>) -> Bool {
        guard canMount, layout.shelfFrame != nil, let canvas = layout.canvas,
              canvas.width > 0, canvas.height > 0 else { return false }
        var flags = document.initialPanelFlags
        flags.insert(TVBezelArtwork.shelfFlag)
        if layout.shape == .wide { flags.insert(TVBezelPictureShape.wideFlag) }
        let environment = Skin2Environment(
            size: .init(width: canvas.width, height: canvas.height),
            safeArea: .init(top: max(0, layout.canvasTopInset)),
            orientation: canvas.height > canvas.width ? .portrait : .landscape,
            device: .tv, displayType: .standard, flags: flags, capabilities: capabilities
        )
        let scale = Skin2Size(width: layout.artworkFrame.width / canvas.width, height: layout.artworkFrame.height / canvas.height)
        // Eligibility uses declared capability. The host may deliver the first image after the mount.
        return Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: scale).provided.pictures.contains("vmu.p1")
    }

    var canMount: Bool {
        document.display != nil && Skin2SourceInfo.accepts(formatVersion: document.formatVersion)
            && SkinKit2Render.supports(document.requires)
    }
}
