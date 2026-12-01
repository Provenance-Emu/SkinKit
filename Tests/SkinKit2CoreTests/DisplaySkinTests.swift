import Foundation
import Testing
@testable import SkinKit2Core

@Suite("Display skins")
struct DisplaySkinTests {
    @Test("Ordinary TV artwork rejects controller inputs")
    func passiveArtwork() {
        let source = skinJSON(children: """
        { "type": "screen", "id": "tube" },
        { "type": "control", "kind": "button", "id": "button", "input": "a" }
        """, extra: #""display":{}"#, requires: "[]")
        let report = Skin2Validator.validate(data: Data(source.utf8))
        #expect(report.errors.contains { $0.pointer == "/root/children/1" && $0.message.contains("TV artwork") })
    }

    @Test("A TV accessory button is usable only while the host offers its capability")
    func interactivePanel() throws {
        let source = skinJSON(children: """
        { "type": "screen", "id": "tube" },
        { "type": "group", "id": "service", "panel": { "name": "service", "needs": ["input.arcade.coin1"] },
          "children": [{ "type": "control", "kind": "button", "id": "coin", "input": "arcade.coin1",
                         "layout": { "frame": [100, 100, 80, 80] } }] }
        """, extra: #""display":{}"#, requires: #"["panels","capabilities","inputs.semantic"]"#)
        let report = Skin2Validator.validate(data: Data(source.utf8))
        #expect(report.errors.isEmpty)
        let document = try Skin2Document.inline(source)
        var environment = Skin2Environment(size: .init(width: 1920, height: 1080), device: .tv)
        #expect(Skin2Resolver.resolve(document, in: environment).displayPanelLayer().controls.isEmpty)
        environment.capabilities = ["input.arcade.coin1"]
        let resolution = Skin2Resolver.resolve(document, in: environment)
        #expect(resolution.displayPanelLayer().controls.map(\.id) == ["coin"])
        #expect(resolution.displayArtworkLayer().controls.isEmpty)
        #expect(resolution.provided.inputs == ["arcade.coin1"])
    }

    @Test("A display skin has a game screen and optional system preferences")
    func screenAndPreferences() throws {
        let source = skinJSON(children: #"{"type":"screen","id":"game"}"#,
                              extra: #""display":{"prefers":["dreamcast"]}"#, requires: "[]")
        let document = try Skin2Document.inline(source)
        #expect(document.display?.prefers == ["dreamcast"])
        #expect(Skin2Validator.validate(data: Data(source.utf8)).isValid)

        let missingScreen = skinJSON(children: "", extra: #""display":{}"#, requires: "[]")
        let report = Skin2Validator.validate(data: Data(missingScreen.utf8))
        #expect(report.errors.contains { $0.pointer == "/root" && $0.message.contains("game screen") })
    }

    @Test("Validation exercises TV shelf and wide host flags together")
    func checksConditionalDisplayForms() {
        let source = skinJSON(children: #"""
        {"type":"screen","id":"tube"},
        {"type":"group","id":"service","visible":{"flag":"tv.shelf"},
         "panel":{"name":"service","needs":["input.arcade.coin1"]},
         "children":[{"type":"control","kind":"button","id":"coin","input":"arcade.coin1",
         "layout":{"frame":[100,100,60,60]},
         "when":[{"flag":"tv.wide","layout":{"frame":[100,100,20,20]}}]}]}
        """#, extra: #""display":{}"#, requires: #"["panels","capabilities","inputs.semantic"]"#)
        let report = Skin2Validator.validate(data: Data(source.utf8))
        #expect(report.warnings.contains {
            $0.pointer == "/root/children/1/children/0" && $0.message.contains("tv.shelf") && $0.message.contains("tv.wide")
        })
    }

    @Test("Controls that cannot receive display focus do not claim host inputs")
    func rejectsNonFocusableDisplayControls() throws {
        let source = skinJSON(children: #"""
        {"type":"screen","id":"tube"},
        {"type":"group","id":"service","panel":{"name":"service","needs":["input.arcade.coin1"]},
         "children":[{"type":"control","id":"pad","kind":"dpad","input":"arcade.coin1",
                      "layout":{"frame":[100,100,80,80]}}]}
        """#, extra: #""display":{}"#, requires: #"["panels","capabilities","inputs.semantic"]"#)
        let report = Skin2Validator.validate(data: Data(source.utf8))
        #expect(report.errors.contains { $0.pointer == "/root/children/1/children/0/kind" })
        let document = try Skin2Document.inline(source)
        let environment = Skin2Environment(size: .init(width: 1920, height: 1080), device: .tv, capabilities: ["input.arcade.coin1"])
        let resolution = Skin2Resolver.resolveDisplayPanels(document, in: environment, mountedScale: .init(width: 1, height: 1))
        #expect(resolution.controls.map(\.id) == ["pad"])
        #expect(resolution.provided.inputs.isEmpty)
    }

    @Test("Display panels can send classic inputs from another system")
    func acceptsInputsAcrossSystems() {
        let source = skinJSON(children: #"""
        {"type":"screen","id":"tube"},
        {"type":"group","id":"service","panel":{"name":"service"},
         "children":[{"type":"control","id":"button","kind":"button","input":"c",
                      "layout":{"frame":[100,100,80,80]}}]}
        """#, extra: #""display":{}"#, gameTypes: #"["com.rileytestut.delta.game.snes"]"#, requires: #"["panels"]"#)
        #expect(Skin2Validator.validate(data: Data(source.utf8)).isValid)

        let unknownInput = source.replacingOccurrences(of: #""input":"c""#, with: #""input":"arcade.unknown""#)
        #expect(Skin2Validator.validate(data: Data(unknownInput.utf8)).errors.contains { $0.message.contains("not a semantic input") })
    }
}
