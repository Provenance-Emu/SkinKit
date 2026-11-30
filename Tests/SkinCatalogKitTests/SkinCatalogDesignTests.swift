import XCTest
@testable import SkinCatalogKit

final class SkinCatalogDesignTests: XCTestCase {
    func testRecentOrderKeepsEligibleLayoutsTogetherAndUnknownLinesSeparate() throws {
        let data = Data(#"""
        {"lines":[{"id":"arcade","name":"Arcade"},null],"skins":[
          {"id":"one","name":"Pad","groupId":"pad","lineId":"arcade","systems":["gamecube"],"downloadURL":"https://example.org/1.deltaskin"},
          {"id":"other","name":"Other","lineId":"unknown","systems":["gamecube"],"downloadURL":"https://example.org/2.deltaskin"},
          {"id":"two","name":"Stick","groupId":"stick","lineId":"arcade","systems":["gamecube"],"downloadURL":"https://example.org/3.deltaskin"},
          {"id":"hidden","name":"Filtered","groupId":"pad","lineId":"arcade","systems":["mame"],"downloadURL":"https://example.org/4.deltaskin"}
        ]}
        """#.utf8)
        let catalog = try SkinCatalog.decode(data)
        let eligible = SkinStoreListing(entries: catalog.skins, policy: .iCube, device: nil).entries
        XCTAssertEqual(eligible.map(\.id), ["one", "other", "two"])
        let families = catalog.familyIndex.families(containing: eligible, in: eligible)
        let cards = SkinCatalogDesign.grouped(families)
        XCTAssertEqual(cards.map(\.id), ["line:arcade", "entry:other"])
        guard case .line(let line, let layouts) = cards[0] else { return XCTFail("Expected collection") }
        XCTAssertEqual(line.name, "Arcade")
        XCTAssertEqual(layouts.flatMap(\.members).map(\.id), ["one", "two"])
    }
}
