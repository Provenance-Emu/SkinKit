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

    func providesVMUShelf(in layout: TVBezelLayout, capabilities: Set<String>,
                          cache: TVBezelShelfEligibilityCache? = nil) -> Bool {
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
        let resolve: () -> Bool = {
            Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: scale).provided.pictures.contains("vmu.p1")
        }
        return cache?.result(document: document, environment: environment, scale: scale, resolve: resolve) ?? resolve()
    }

    var canMount: Bool {
        document.display != nil && Skin2SourceInfo.accepts(formatVersion: document.formatVersion)
            && SkinKit2Render.supports(document.requires)
    }
}


/// The current stage needs only its last answer. A full document comparison also catches replacement content
/// under the same identifier, while the resolver environment and scale capture every layout input.
final class TVBezelShelfEligibilityCache {
    private struct Key: Equatable {
        let document: Skin2Document
        let environment: Skin2Environment
        let scale: Skin2Size
    }

    private let lock = NSLock()
    private var entry: (key: Key, providesShelf: Bool)?

    func result(document: Skin2Document, environment: Skin2Environment, scale: Skin2Size, resolve: () -> Bool) -> Bool {
        let key = Key(document: document, environment: environment, scale: scale)
        return lock.withLock {
            if let entry, entry.key == key { return entry.providesShelf }
            let providesShelf = resolve()
            entry = (key, providesShelf)
            return providesShelf
        }
    }
}
