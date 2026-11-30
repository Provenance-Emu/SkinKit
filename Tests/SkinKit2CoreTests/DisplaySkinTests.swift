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
}
