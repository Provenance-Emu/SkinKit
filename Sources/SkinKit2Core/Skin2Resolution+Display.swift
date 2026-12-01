public extension Skin2Resolution {
    /// Keeps the resolved panel groups and their ancestors, ready to mount over a display.
    /// Frames still describe the original layout. Invisible controls do not create live input targets.
    func displayPanelLayer() -> Self {
        var layer = self
        layer.root.children = root.children.compactMap { $0.displayPanels }
        layer.root.removeInvisibleHitFrames(parentOpacity: 1)
        if layer.panels.contains(where: \.handleReachable) {
            let reachableIDs = Set(layer.controls.filter { $0.hitFrame != nil }.compactMap(\.id))
            for index in layer.panels.indices where layer.panels[index].handleReachable {
                layer.panels[index].handleReachable = layer.panels[index].panel.handleID.map(reachableIDs.contains) ?? false
            }
        }
        return layer
    }

    /// Keeps the static art and game screen for a display's background image or shader texture.
    func displayArtworkLayer() -> Self {
        var layer = self
        layer.root.children = root.children.compactMap { $0.displayArtwork }
        layer.panels = []
        layer.provided = .none
        return layer
    }
}

private extension Skin2ResolvedNode {
    mutating func removeInvisibleHitFrames(parentOpacity: Double) {
        let effectiveOpacity = parentOpacity * opacity
        if effectiveOpacity <= Skin2Provided.minimumOpacity { hitFrame = nil }
        for index in children.indices { children[index].removeInvisibleHitFrames(parentOpacity: effectiveOpacity) }
    }

    var displayPanels: Self? {
        if node.panel != nil { return self }
        let panels = children.compactMap { $0.displayPanels }
        guard !panels.isEmpty else { return nil }
        var ancestor = self
        ancestor.children = panels
        return ancestor
    }

    var displayArtwork: Self? {
        guard node.panel == nil else { return nil }
        var artwork = self
        artwork.children = children.compactMap { $0.displayArtwork }
        return artwork
    }
}
