import Foundation
import SkinKit2Core
import Testing
@testable import SkinKitBezelsUI

struct TVBezelPanelContentTests {
    private func document(display: String = #""display":{},"#, features: String,
                          children: String = "") throws -> Skin2Document {
        let json = #"""
        {
          "formatVersion":"2.0","identifier":"fixture.tv","name":"Test TV",
          "gameTypes":["com.rileytestut.delta.game.dc"],
          "reference":{"shortSide":1080,"minScale":1,"maxScale":1},
          "requires":[\#(features)],\#(display)
          "root":{"type":"group","children":[\#(children)]}
        }
        """#
        return try Skin2Document.load(data: Data(json.utf8))
    }

    @Test("Only display documents supported by the current renderer can mount")
    func checksRequiredFeatures() throws {
        #expect(TVBezelPanelContent(document: try document(features: #""panels","screens.accessory""#)).canMount)
        #expect(!TVBezelPanelContent(document: try document(features: #""panels","effects.ci""#)).canMount)
        #expect(!TVBezelPanelContent(document: try document(display: "", features: #""panels""#)).canMount)
    }

    @Test("Only a mountable live VMU can request a built-in TV's shelf")
    func checksLiveVMU() throws {
        let lcd = #"{"type":"screen","id":"lcd","source":"vmu.p1"}"#
        let panel = #"{"type":"group","panel":{"name":"vmu"},"children":[\#(lcd)]}"#
        #expect(TVBezelPanelContent(document: try document(features: #""panels""#, children: panel)).hasVMU)
        #expect(!TVBezelPanelContent(document: try document(features: #""effects.ci""#, children: panel)).hasVMU)
        #expect(!TVBezelPanelContent(document: try document(features: #""panels""#, children: lcd)).hasVMU)
    }

    @Test("A replacement custom provider gets its own asset cache identity")
    func assetProviderIdentity() throws {
        let document = try document(features: #""panels""#)
        let first = TVBezelPanelContent(document: document, asset: { _ in Data([1]) })
        let replacement = TVBezelPanelContent(document: document, asset: { _ in Data([2]) })
        let versioned = TVBezelPanelContent(document: document, asset: { _ in Data([3]) }, assetIdentity: "v3")
        #expect(first.assetIdentity != nil)
        #expect(first.assetIdentity != replacement.assetIdentity)
        #expect(versioned.assetIdentity == "v3")
        #expect(TVBezelPanelContent(document: document).assetIdentity == nil)
    }
}
