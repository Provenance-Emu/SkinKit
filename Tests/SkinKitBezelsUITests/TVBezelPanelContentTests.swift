import Foundation
import SkinKit2Core
import Testing
@testable import SkinKitBezelsUI

struct TVBezelPanelContentTests {
    @Test("Only display documents supported by the current renderer can mount")
    func checksRequiredFeatures() throws {
        func content(display: String = #""display":{},"#, features: String) throws -> TVBezelPanelContent {
            let json = #"""
            {
              "formatVersion":"2.0","identifier":"fixture.tv","name":"Test TV",
              "gameTypes":["com.rileytestut.delta.game.dc"],
              "reference":{"shortSide":1080,"minScale":1,"maxScale":1},
              "requires":[\#(features)],\#(display)
              "root":{"type":"group"}
            }
            """#
            let document = try Skin2Document.load(data: Data(json.utf8))
            return TVBezelPanelContent(document: document)
        }

        #expect(try content(features: #""panels","screens.accessory""#).canMount)
        #expect(try !content(features: #""panels","effects.ci""#).canMount)
        #expect(try !content(display: "", features: #""panels""#).canMount)
    }
}
