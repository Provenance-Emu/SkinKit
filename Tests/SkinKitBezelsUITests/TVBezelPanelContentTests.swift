import Foundation
import SkinKit2Core
import SkinKitBezels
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

    @Test("A TV shelf requires a usable VMU at the candidate layout")
    func checksLiveVMU() throws {
        let bezel = try #require(TVBezelCatalog.bezel(id: "dorm-tv"))
        let layout = try #require(TVBezelLayout(bezel: bezel, container: .init(width: 430, height: 932),
                                               pictureAspect: .init(width: 4, height: 3), seat: .back, shelf: true))
        let lcd = #"{"type":"screen","id":"lcd","source":"vmu.p1","layout":{"frame":[100,100,300,200]}}"#
        let panel = #"{"type":"group","panel":{"name":"vmu","needs":["input.arcade.coin1"]},"visible":{"flag":"tv.shelf"},"children":[\#(lcd)]}"#
        let content = TVBezelPanelContent(document: try document(features: #""panels""#, children: panel))
        let insufficient: Set<String> = ["picture.vmu.p1"]
        let available = insufficient.union(["input.arcade.coin1"])
        let bundled = TVBezelPanelContent(document: try TVBezelArtwork.document(for: bezel))
        #expect(bundled.providesVMUShelf(in: layout, capabilities: insufficient))
        #expect(!content.providesVMUShelf(in: layout, capabilities: insufficient))
        #expect(content.providesVMUShelf(in: layout, capabilities: available))

        let hidden = panel.replacingOccurrences(of: "tv.shelf", with: "never")
        let hiddenContent = TVBezelPanelContent(document: try document(features: #""panels""#, children: hidden))
        #expect(!hiddenContent.providesVMUShelf(in: layout, capabilities: available))
        let artwork = TVBezelPanelContent(document: try document(features: #""panels""#, children: lcd))
        #expect(!artwork.providesVMUShelf(in: layout, capabilities: available))
    }

    @Test("Unchanged shelf inputs reuse the cached result")
    func shelfEligibilityCache() throws {
        let cache = TVBezelShelfEligibilityCache()
        let original = try document(features: #""panels""#)
        let replacement = try document(features: #""panels","screens.accessory""#)
        let size = Skin2Size(width: 430, height: 932)
        var environment = Skin2Environment(size: size, orientation: .portrait, device: .tv, displayType: .standard)
        var scale = Skin2Size(width: 1, height: 1)
        var resolutions = 0
        func result(for document: Skin2Document, then value: Bool) -> Bool {
            cache.result(document: document, environment: environment, scale: scale) {
                resolutions += 1
                return value
            }
        }

        #expect(!result(for: original, then: false))
        #expect(!result(for: original, then: true))
        #expect(resolutions == 1)

        environment.capabilities.insert("picture.vmu.p1")
        #expect(result(for: original, then: true))
        scale = .init(width: 0.5, height: 0.5)
        #expect(!result(for: original, then: false))
        #expect(original.identifier == replacement.identifier)
        #expect(result(for: replacement, then: true))
        #expect(resolutions == 4)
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
