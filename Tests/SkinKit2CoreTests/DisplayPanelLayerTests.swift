import Testing
@testable import SkinKit2Core

struct DisplayPanelLayerTests {
    @Test("Display art and live panels partition the resolved TV without moving either layer")
    func partitionsDisplay() throws {
        let children = #"""
        {"type":"screen","id":"tube","layout":{"frame":[20,20,300,200]}},
        {"type":"screen","id":"staticLCD","source":"vmu.p2","layout":{"frame":[20,20,100,100]}},
        {"type":"group","id":"room","opacity":0.8,"children":[
          {"type":"shape","id":"cabinet","shape":{"kind":"rect"}},
        """# + PanelTests.panel(open: true) + "]}"
        let document = try Skin2Document.inline(skinJSON(children: children, extra: #""display":{}"#))
        let environment = Skin2Environment(size: .init(width: 400, height: 300), device: .tv,
                                           flags: ["panel.vmu.open"], capabilities: ["picture.vmu.p1", "picture.vmu.p2"])
        let resolved = Skin2Resolver.resolve(document, in: environment)
        let panels = resolved.displayPanelLayer()
        let artwork = resolved.displayArtworkLayer()

        #expect(panels.root.children.map(\.id) == ["room"])
        #expect(panels.node(id: "room")?.children.map(\.id) == ["vmuPanel"])
        #expect(panels.node(id: "room")?.opacity == resolved.node(id: "room")?.opacity)
        #expect(panels.root.frame == resolved.root.frame)
        #expect(panels.node(id: "vmuPanel.lcd") == resolved.node(id: "vmuPanel.lcd"))
        #expect(panels.panels == resolved.panels)
        #expect(panels.provided.pictures == ["vmu.p1"])
        #expect(panels.screens.isEmpty)
        #expect(artwork.root.children.map(\.id) == ["tube", "staticLCD", "room"])
        #expect(artwork.node(id: "room")?.children.map(\.id) == ["cabinet"])
        #expect(artwork.screens == resolved.screens)
        #expect(artwork.panels.isEmpty)
        #expect(artwork.provided == .none)
    }
}
