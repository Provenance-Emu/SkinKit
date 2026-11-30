public extension Skin2Resolution {
    /// Keeps the resolved panel groups and their ancestors, ready to mount over a display.
    /// The frames, flags, panel metadata and provision report still describe the original layout.
    func displayPanelLayer() -> Self {
        var layer = self
        layer.root.children = root.children.compactMap { $0.displayPanels }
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
