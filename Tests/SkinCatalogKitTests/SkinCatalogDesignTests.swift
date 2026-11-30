import XCTest
@testable import SkinCatalogKit

final class SkinCatalogDesignTests: XCTestCase {
    func testRecentOrderKeepsEligibleLayoutsTogetherAndUnknownLinesSeparate() throws {
        let data = Data(#"""
        {"lines":[{"id":"arcade","name":"Arcade"},null],"skins":[
          {"id":"one","name":"Pad","groupId":"pad","lineId":"arcade","downloadURL":"https://example.org/1"},
          {"id":"other","name":"Other","lineId":"unknown","downloadURL":"https://example.org/2"},
          {"id":"two","name":"Stick","groupId":"stick","lineId":"arcade","downloadURL":"https://example.org/3"},
          {"id":"hidden","name":"Filtered","groupId":"pad","lineId":"arcade","downloadURL":"https://example.org/4"}
        ]}
        """#.utf8)
        let catalog = try SkinCatalog.decode(data)
        let eligible = Array(catalog.skins.prefix(3))
        let families = catalog.familyIndex.families(containing: eligible, in: eligible)
        let cards = SkinCatalogDesign.grouped(families)
        XCTAssertEqual(cards.map(\.id), ["line:arcade", "entry:other"])
        guard case .line(let line, let layouts) = cards[0] else { return XCTFail("Expected collection") }
        XCTAssertEqual(line.name, "Arcade")
        XCTAssertEqual(layouts.flatMap(\.members).map(\.id), ["one", "two"])
    }
}
