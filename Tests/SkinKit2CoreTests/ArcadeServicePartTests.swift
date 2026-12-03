import Foundation
import Testing
@testable import SkinKit2Core

@Suite("std.arcadeService and the arcade service fixture")
struct ArcadeServicePartTests {
    static let all: Set<String> = ["input.arcade.coin1", "input.arcade.service", "input.arcade.test"]

    static func doc(_ children: String) throws -> Skin2Document {
        try Skin2Document.inline(skinJSON(children: children, gameTypes: #"["com.rileytestut.delta.game.dc"]"#))
    }

    static func resolve(_ doc: Skin2Document, _ capabilities: Set<String>) -> Skin2Resolution {
        Skin2Resolver.resolve(doc, in: Skin2Environment(size: Skin2Size(width: 390, height: 844), capabilities: capabilities))
    }

    static let part = #"{ "use": "std.arcadeService", "id": "s", "layout": { "size": { "width": 240, "height": 72 } } }"#

    @Test("std.arcadeService is a plate with coin, service and test buttons")
    func expandsToThreeSemanticButtons() throws {
        let doc = try Self.doc(Self.part)
        for id in ["s.plate", "s.coinFace", "s.coinSlot", "s.serviceFace", "s.testFace"] { #expect(doc.node(id: id) != nil, "\(id)") }
        #expect(doc.node(id: "s.coin")?.inputNames == ["arcade.coin1"])
        #expect(doc.node(id: "s.service")?.inputNames == ["arcade.service"])
        #expect(doc.node(id: "s.test")?.inputNames == ["arcade.test"])
        #expect(doc.mentionedCapabilities == Self.all)

        let r = Self.resolve(doc, Self.all)
        #expect(Set(r.controls.compactMap(\.node.id)) == ["s.coin", "s.service", "s.test"])
        #expect(r.provided.inputs == ["arcade.coin1", "arcade.service", "arcade.test"])
        // The buttons sit side by side inside the plate.
        let plate = try #require(r.node(id: "s.plate")?.frame)
        let frames = try ["s.coin", "s.service", "s.test"].map { try #require(r.node(id: $0)?.frame) }
        for f in frames { #expect(plate.contains(f)) }
        #expect(frames[0].maxX <= frames[1].minX && frames[1].maxX <= frames[2].minX)
    }

    @Test("Each button is present only while the app has wired its input")
    func buttonsFollowTheirCapabilities() throws {
        let doc = try Self.doc(Self.part)
        #expect(Self.resolve(doc, []).controls.isEmpty)
        let coinOnly = Self.resolve(doc, ["input.arcade.coin1"])
        #expect(coinOnly.controls.compactMap(\.node.id) == ["s.coin"])
        #expect(coinOnly.provided.inputs == ["arcade.coin1"])
    }

    @Test("The coin parameter picks the player's coin slot")
    func coinParameterIsPassedThrough() throws {
        let doc = try Self.doc(##"{ "use": "std.arcadeService", "id": "s", "with": { "coin": "arcade.coin2", "coinColor": "#FF0000" } }"##)
        #expect(doc.node(id: "s.coin")?.inputNames == ["arcade.coin2"])
        #expect(doc.mentionedCapabilities.contains("input.arcade.coin2") && !doc.mentionedCapabilities.contains("input.arcade.coin1"))
    }

    @Test("Using std.arcadeService is parts.std@2.2")
    func usingItNeedsStdParts22() throws {
        let json = skinJSON(children: Self.part, requires: "[]")
        let source = try Skin2JSON.parse(Data(json.utf8))
        let used = Skin2Features.used(source: source, documents: [try Skin2Document.load(json: source)])
        #expect(used.contains("parts.std@2.2") && used.contains("parts") && used.contains("inputs.semantic"))
        #expect(!used.contains("parts.std@2.1") && !used.contains("parts.std@2.0"))
        #expect(Skin2StdParts.featureName22 == "parts.std@2.2" && Skin2StdParts.parts22 == ["std.arcadeService"])
        #expect(Skin2Features.all.contains("parts.std@2.2"))
    }

    // MARK: The fixture

    static let fixture = "arcade-service"

    @Test("The fixture requires parts.std@2.2 and keeps the panel optional")
    func fixtureRequiresStdParts22() throws {
        let doc = try Skin2Document.fixture(Self.fixture)
        #expect(doc.requires.contains("parts.std@2.2"))
        #expect(Set(doc.optional) == ["capabilities", "panels", "inputs.semantic"])
        let panel = try #require(doc.panels.first)
        #expect(panel.name == "service" && panel.needs == ["input.arcade.coin1"] && panel.presentation == .fixed)
    }

    @Test("The fixture shows the panel on every trait only while coin 1 is wired")
    func fixturePanelFollowsCoin1() throws {
        let doc = try Skin2Document.fixture(Self.fixture)
        for trait in Skin2TraitSet.sets(for: doc) {
            var environment = trait.environment
            #expect(Skin2Resolver.resolve(doc, in: environment).node(id: "svc.plate") == nil, "\(trait.name)")
            environment.capabilities = Self.all
            let r = Skin2Resolver.resolve(doc, in: environment)
            #expect(r.provided.inputs == ["arcade.coin1", "arcade.service", "arcade.test"], "\(trait.name)")
            let plate = try #require(r.node(id: "svc.plate")?.frame)
            for id in ["main", "a", "b", "start"] {
                if let other = r.node(id: id)?.frame { #expect(!plate.overlaps(other), "\(trait.name): plate over \(id)") }
            }
        }
    }
}
