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

    @Test("A capability cannot move static artwork out from under mounted panels")
    func rejectsStaticArtworkShift() throws {
        let children = #"""
        {"type":"screen","id":"tube","layout":{"frame":[20,20,300,200]}},
        {"type":"group","stack":{"axis":"horizontal","spacing":0},"children":[
          {"type":"group","id":"coinPanel","panel":{"name":"coin","needs":["input.arcade.coin1"]},
           "layout":{"size":{"width":80,"height":80}},
           "children":[{"type":"control","id":"coin","kind":"button","input":"arcade.coin1"}]},
          {"type":"shape","id":"cabinet","shape":{"kind":"rect"},"layout":{"size":{"width":100,"height":100}}}
        ]}
        """#
        let document = try Skin2Document.inline(skinJSON(children: children, extra: #""display":{}"#))
        var environment = Skin2Environment(size: .init(width: 400, height: 300), device: .tv)
        let artwork = Skin2Resolver.resolve(document, in: environment).displayArtworkLayer()
        environment.capabilities = ["input.arcade.coin1"]
        let live = Skin2Resolver.resolve(document, in: environment)
        #expect(live.node(id: "cabinet")?.frame != artwork.node(id: "cabinet")?.frame)
        #expect(live.node(id: "coin") != nil)

        let mounted = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: .init(width: 1, height: 1))
        #expect(mounted.controls.isEmpty)
        #expect(mounted.provided == .none)
    }

    @Test("Mounted pictures, controls and closed shelf handles must meet their on-screen minima")
    func mountedProvisionUsesDestinationPoints() throws {
        let children = #"{"type":"screen","id":"tube"},"#
            + PanelTests.panel(extraChildren: ProvidedTests.coin(frame: "[0,60,60,60]"))
        let document = try Skin2Document.inline(skinJSON(children: children, extra: #""display":{}"#))
        var environment = Skin2Environment(size: .init(width: 3840, height: 2160), device: .tv,
                                          capabilities: ["picture.vmu.p1", "input.arcade.coin1"])
        let unitScale = Skin2Size(width: 1, height: 1)
        let halfHeight = Skin2Size(width: 1, height: 0.5)
        let quarterScale = Skin2Size(width: 0.25, height: 0.25)

        let closed = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: unitScale)
        #expect(closed.provided.pictures == ["vmu.p1"])
        #expect(closed.provided.inputs == ["arcade.coin1"])
        let closedSmall = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: halfHeight)
        #expect(closedSmall.panels.first?.handleReachable == false)
        #expect(closedSmall.provided.pictures.isEmpty)

        environment.flags = ["panel.vmu.open"]
        let open = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: halfHeight)
        #expect(open.provided.pictures == ["vmu.p1"])
        #expect(open.provided.inputs.isEmpty)
        let openSmall = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: quarterScale)
        #expect(openSmall.provided.pictures.isEmpty && openSmall.provided.inputs.isEmpty)
        #expect(openSmall.node(id: "vmuPanel.lcd")?.frame == open.node(id: "vmuPanel.lcd")?.frame)
    }

    @Test("Invisible mounted buttons and shelf handles give up input and provision")
    func hiddenControlsAreNotInteractive() throws {
        let hiddenButton = ProvidedTests.coin("hidden", frame: "[0,60,60,60]", extra: #","opacity":0"#)
        let fadedAncestor = #"{"type":"group","opacity":0,"children":[\#(ProvidedTests.coin("faded", frame: "[60,60,60,60]"))]}"#
        let visibleButton = ProvidedTests.coin("visible", frame: "[60,0,60,60]", input: "arcade.coin2")
        let hiddenTab = #"{"type":"control","id":"tab","kind":"action","input":"togglePanel","opacity":0,"layout":{"frame":[0,0,48,48]}}"#
        let children = #"{"type":"screen","id":"tube"},"#
            + PanelTests.panel(tab: hiddenTab, extraChildren: [hiddenButton, fadedAncestor, visibleButton].joined(separator: ","))
        let document = try Skin2Document.inline(skinJSON(children: children, extra: #""display":{}"#))
        var environment = Skin2Environment(size: .init(width: 400, height: 300), device: .tv,
                                          capabilities: ["picture.vmu.p1", "input.arcade.coin1", "input.arcade.coin2"])
        let scale = Skin2Size(width: 1, height: 1)

        let closed = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: scale)
        #expect(closed.panels.first?.handleReachable == false)
        #expect(closed.provided.pictures.isEmpty)
        #expect(closed.controls.allSatisfy { $0.hitFrame == nil })

        environment.flags = ["panel.vmu.open"]
        let open = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: scale)
        #expect(open.controls.filter { $0.hitFrame != nil }.map(\.id) == ["visible"])
        #expect(open.provided.inputs == ["arcade.coin2"])
    }
}
