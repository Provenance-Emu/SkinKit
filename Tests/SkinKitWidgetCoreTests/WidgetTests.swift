import XCTest
import SkinKitWidgetCore

final class WidgetTests: XCTestCase {
    func testNamedFontRequiresV3AndCannotLoadExternalResources() throws {
        let face = try WidgetFontName("Example-Medium")
        let appearance = WidgetAppearance(font: .rounded, fontName: face)
        let doc = try WidgetStyleDocument(format: .widgets3, id: "test.font", name: "Font", appearance: appearance) {
            Widget(.actionTile) { Fill(.token(.surface)) }
        }
        let bytes = try doc.exportJSON()
        XCTAssertEqual(try WidgetStyleDocument.importJSON(bytes), doc)
        let json = String(decoding: bytes, as: UTF8.self)
        for invalid in ["", "../face", "https://example.org", "a b", String(repeating: "a", count: 64)] {
            XCTAssertThrowsError(try WidgetFontName(invalid))
        }
        let old = json.replacingOccurrences(of: "widgets/3", with: "widgets/2")
        XCTAssertThrowsError(try WidgetStyleDocument.importJSON(Data(old.utf8)))
    }

    private func lagoon() throws -> WidgetStyleDocument {
        try WidgetStyleDocument(format: .widgets1, id: "org.provenance.bubble2000",
                                name: "Bubble 2000", base: .standard1) {
            Widget(.actionTile) {
                Face(.roundedRect(radius: 16))
                Fill(.token(.surface))
                Ink(.token(.text))
                Material(.gloss, intensity: 0.35)
                When(.selected) { Fill(.token(.selection)) }
                When(.pressed) { OffsetY(1) }
                When(.focused) { Ring(.token(.focus), width: 3) }
            }
        }
    }

    func testLagoonParity() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Lagoon.skwidgets", withExtension: "json",
                                               subdirectory: "Fixtures"))
        let imported = try WidgetStyleDocument.importJSON(Data(contentsOf: url))
        let built = try lagoon()
        XCTAssertEqual(imported, built)
        let data = try built.exportJSON()
        XCTAssertEqual(data, try imported.exportJSON())
        XCTAssertEqual(built, try JSONDecoder().decode(WidgetStyleDocument.self, from: data))
        XCTAssertEqual(try WidgetStyleDocument.importJSON(data).exportJSON(), data)
        let active: Set<WidgetState> = [.selected, .focused, .pressed]
        let resolved = imported.resolve(.actionTile, states: active)
        XCTAssertEqual(resolved["fill"], .fill(.token(.selection)))
        XCTAssertEqual(resolved["material"], .material(.gloss, intensity: 0.35))
        XCTAssertEqual(resolved["ring"], .ring(.token(.focus), width: 3))
        XCTAssertEqual(resolved["offsetY"], .offsetY(1))
        XCTAssertEqual(imported.resolve(.actionTile, states: active, reduceMotion: true)["offsetY"], .offsetY(0))
        XCTAssertEqual(imported.resolve(.primaryButton)["fill"], .fill(.token(.primary)))
    }

    func testStateOrderAndAtomicReplacement() throws {
        let doc = try WidgetStyleDocument(id: "test.style", name: "🫧") {
            Widget(.tab) {
                Face(.capsule)
                When(.disabled) { Fill(.token(.muted)) }
                When(.focused) { Fill(.token(.focus)) }
                When(.pressed) { Fill(.hex("#0055ffaa")) }
                When(.selected) { Fill(.token(.accent)) }
            }
            Widget(.panel) { Face(.rectangle) }
            Widget(.badge) {}
        }
        XCTAssertEqual(try WidgetStyleDocument.importJSON(doc.exportJSON()), doc)
        XCTAssertEqual(doc.resolve(.tab, states: [.selected, .pressed])["fill"], .fill(.hex("#0055ffaa")))
        XCTAssertEqual(doc.resolve(.tab, states: [.pressed, .focused])["fill"], .fill(.token(.focus)))
        let disabled = doc.resolve(.tab, states: Set(WidgetState.allCases))
        XCTAssertEqual(disabled["fill"], .fill(.token(.muted)))
        XCTAssertEqual(disabled["offsetY"], .offsetY(0))
        XCTAssertEqual(disabled["ring"], .ring(.token(.focus), width: 2))
    }

    func testBuilderRejectsInvalidValuesAndDuplicates() {
        for item: WidgetProperty in [.offsetY(.nan), .offsetY(-1), .offsetY(3), .ring(.token(.text), width: 0),
                                     .material(.crt, intensity: .infinity), .face(.roundedRect(radius: 33)),
                                     .ink(.hex("#xyz"))] {
            XCTAssertThrowsError(try WidgetStyleDocument(id: "test.style", name: "Test") {
                Widget(.badge) { When(.focused) { item } }
            })
        }
        XCTAssertThrowsError(try WidgetStyleDocument(id: "test.style", name: "Test") {
            Widget(.tab) {}
            Widget(.tab) {}
        })
        XCTAssertThrowsError(try WidgetStyleDocument(id: "test.style", name: "Test") {
            Widget(.tab) { OffsetY(1); OffsetY(0) }
        })
        XCTAssertThrowsError(try WidgetStyleDocument(id: "test.style", name: "Test") {
            Widget(.tab) { When(.pressed) {}; When(.pressed) {} }
        })
    }

    func testInvalidJSON() throws {
        let text = try XCTUnwrap(String(data: lagoon().exportJSON(), encoding: .utf8))
        let mutations = [
            ("widgets/1", "widgets/2"), ("standard/1", "custom"), ("actionTile", "menu"),
            ("$text", "$unknown"), ("gloss", "script"), ("focused", "hover"), ("org.provenance.bubble2000", "bad"),
            (#""radius":16"#, #""radius":33"#), (#""width":3"#, #""width":0"#), ("0.35", "1.1"),
            (#""offsetY":1"#, #""states":{}"#), (#""offsetY":1"#, #""offsetY":null"#),
            (#""offsetY":1"#, #""offsetY":1,"off\u0073etY":2"#), ("roundedRect", "capsule"),
            (#""gloss""#, #""gloss","url":"file""#), (#""id":"#, #""id":"test.id","id":"#)
        ]
        for (key, replacement) in mutations {
            let invalid = text.replacingOccurrences(of: key, with: replacement)
            XCTAssertNotEqual(invalid, text)
            XCTAssertThrowsError(try WidgetStyleDocument.importJSON(Data(invalid.utf8)), key)
        }
        XCTAssertThrowsError(try WidgetStyleDocument.importJSON(Data(repeating: 32, count: 65_537)))
        XCTAssertThrowsError(try WidgetStyleDocument.importJSON(Data(String(repeating: #"{"a":"#, count: 13).utf8))) {
            XCTAssertEqual($0 as? WidgetStyleError, .invalid("excess nesting"))
        }
    }
}
