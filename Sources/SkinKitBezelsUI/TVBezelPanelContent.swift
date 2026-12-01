import Foundation
import SkinKit2Core
import SkinKit2Render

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

    var hasVMU: Bool {
        guard canMount else { return false }
        func containsVMU(_ node: Skin2Node, inPanel: Bool) -> Bool {
            let inPanel = inPanel || node.panel != nil
            return (inPanel && node.isAccessoryScreen && node.source == "vmu.p1" && !node.duplicate)
                || node.children.contains { containsVMU($0, inPanel: inPanel) }
        }
        return containsVMU(document.root, inPanel: false)
    }

    var canMount: Bool {
        document.display != nil && Skin2SourceInfo.accepts(formatVersion: document.formatVersion)
            && SkinKit2Render.supports(document.requires)
    }
}
