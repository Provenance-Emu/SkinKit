import SkinKitWidgetCore
@testable import SkinKitWidgets
import SkinKitBezels
import XCTest

final class SurfaceTests: XCTestCase {
    func testSelectedTabSymbolsUseTheSameInkAsTheirLabels() {
        for style in ConsoleStyle.allCases {
            for hot in [false, true] {
                XCTAssertEqual(style.glyphInk(.tab, icon: "gearshape", selected: true, hot: hot),
                               style.strongInk(.tab), style.preference)
            }
        }
    }

    func testConsolePreferences() {
        XCTAssertNil(ConsoleStyle(nil))
        XCTAssertNil(ConsoleStyle(preference: "classic"))
        XCTAssertNil(ConsoleStyle(preference: "unknown"))
        XCTAssertEqual(Set(ConsoleStyle.allCases.map(\.preference)),
                       ["afterglow", "walnut76", "workbench", "studioRGB", "atomicViolet", "aquaGT", "bubble2000"])
        for style in ConsoleStyle.allCases {
            XCTAssertEqual(ConsoleStyle(style.theme), style)
            XCTAssertEqual(ConsoleStyle(preference: style.preference), style)
        }
    }

    func testConsoleDiscsAreScopedToViolet() {
        XCTAssertNil(WidgetTheme.walnut76.discTint(for: "gearshape"))
        let colors = ["square.and.arrow.down", "clock.arrow.circlepath", "gamecontroller", "gearshape"]
            .compactMap { WidgetTheme.atomicViolet.discTint(for: $0) }
        XCTAssertEqual(Set(colors).count, 4)
    }

    func testReferenceMatrix() throws {
        for theme in [WidgetTheme.afterglow, .workbench, .bubble2000, .walnut76, .studioRGB, .atomicViolet, .aquaGT] {
            let decoded = try WidgetStyleDocument.importJSON(theme.document.exportJSON())
            XCTAssertEqual(decoded, theme.document)
            for role in WidgetRole.allCases {
                for mask in 0..<16 {
                    let states = Set(WidgetState.allCases.enumerated().compactMap {
                        mask & (1 << $0.offset) != 0 ? $0.element : nil
                    })
                    let style = Surface(theme, role: role, states: states, reduceMotion: false,
                                        reduceTransparency: false, increasedContrast: false)
                    XCTAssertGreaterThanOrEqual(style.ink.contrast(with: style.fill), 4.5)
                    let bounds = style.finishBounds(at: style.intensity)
                    XCTAssertGreaterThanOrEqual(style.ink.contrast(with: bounds.dark), 4.5)
                    XCTAssertGreaterThanOrEqual(style.ink.contrast(with: bounds.light), 4.5)
                    if states.contains(.focused) {
                        XCTAssertGreaterThanOrEqual(try XCTUnwrap(style.ring).contrast(with: style.fill), 3)
                        XCTAssertGreaterThanOrEqual(style.width, 3)
                    }
                    if states.contains(.disabled) { XCTAssertEqual(style.travel, 0) }
                    let reduced = Surface(theme, role: role, states: states, reduceMotion: true,
                                          reduceTransparency: true, increasedContrast: false)
                    XCTAssertNil(reduced.finish)
                    XCTAssertEqual(reduced.travel, 0)
                }
            }
        }
    }

    func testImportedStyleAndAccessibilityOverrides() throws {
        let style = try WidgetStyleDocument(id: "test.flat", name: "Flat") {
            Widget(.actionTile) {
                Face(.rectangle)
                Fill(.hex("#ffffff80"))
                Ink(.hex("#FFFFFF"))
                Material(.gloss, intensity: 0.4)
                When(.focused) { Ring(.hex("#ffffff"), width: 1) }
                When(.pressed) { OffsetY(2) }
            }
        }
        let imported = try WidgetStyleDocument.importJSON(style.exportJSON())
        let theme = WidgetTheme(document: imported, palette: [:])
        let normal = Surface(theme, role: .actionTile, states: [.pressed], reduceMotion: false,
                             reduceTransparency: false, increasedContrast: false)
        XCTAssertEqual(normal.travel, 2)
        XCTAssertLessThanOrEqual(normal.intensity, 0.4)
        XCTAssertEqual(normal.fill.alpha, 1)
        let accessible = Surface(theme, role: .actionTile, states: [.focused, .pressed], reduceMotion: true,
                                 reduceTransparency: false, increasedContrast: true)
        XCTAssertEqual(accessible.travel, 0)
        XCTAssertNil(accessible.finish)
        XCTAssertEqual(accessible.width, 4)
        XCTAssertGreaterThanOrEqual(accessible.ink.contrast(with: accessible.fill), 7)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(accessible.ring).contrast(with: accessible.fill), 3)
    }

    func testIncreasedContrastAdjustsImportedMidtones() throws {
        for gray in ["#777777", "#666666"] {
            let style = try WidgetStyleDocument(id: "test.midtone", name: "Midtone") {
                Widget(.panel) { Fill(.hex(gray)) }
            }
            let imported = try WidgetStyleDocument.importJSON(style.exportJSON())
            let theme = WidgetTheme(document: imported, palette: [:])
            let normal = Surface(theme, role: .panel, states: [], reduceMotion: false,
                                 reduceTransparency: false, increasedContrast: false)
            XCTAssertEqual(normal.fill.description, gray + "FF")
            let accessible = Surface(theme, role: .panel, states: [.focused], reduceMotion: false,
                                     reduceTransparency: false, increasedContrast: true)
            XCTAssertNotEqual(normal.fill, accessible.fill)
            XCTAssertGreaterThanOrEqual(accessible.ink.contrast(with: accessible.fill), 7)
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(accessible.ring).contrast(with: accessible.fill), 3)
        }
    }

    func testScanLinesCannotDarkenMidtoneBelowMinimumContrast() throws {
        let style = try WidgetStyleDocument(id: "test.crt", name: "CRT") {
            Widget(.panel) {
                Fill(.hex("#777777"))
                Material(.crt, intensity: 1)
            }
        }
        let imported = try WidgetStyleDocument.importJSON(style.exportJSON())
        let theme = WidgetTheme(document: imported, palette: [:])
        let normal = Surface(theme, role: .panel, states: [], reduceMotion: false,
                             reduceTransparency: false, increasedContrast: false)
        XCTAssertGreaterThan(normal.intensity, 0)
        XCTAssertLessThan(normal.intensity, 1)
        let channel = (119.0 / 255) * (1 - 0.38 * normal.intensity)
        let ratio = (pow((channel + 0.055) / 1.055, 2.4) + 0.05) / 0.05
        XCTAssertGreaterThanOrEqual(ratio, 4.5)
    }

    func testClearFillRetainsItsOpaqueBackingInAccessibilityModes() throws {
        let style = try WidgetStyleDocument(id: "test.clear", name: "Clear") {
            Widget(.actionTile) { Fill(.hex("#00000000")) }
        }
        let theme = WidgetTheme(document: style, palette: WidgetTheme.workbench.palette)
        for flat in [false, true] {
            let resolved = Surface(theme, role: .actionTile, states: [], reduceMotion: false,
                                   reduceTransparency: flat, increasedContrast: !flat)
            XCTAssertEqual(resolved.fill, theme.palette[.surface])
            XCTAssertEqual(resolved.fill.alpha, 1)
        }
    }

    func testMonitorPair() throws {
        let bezel = try XCTUnwrap(TVBezelCatalog.bezel(id: WidgetTheme.bubbleMonitorID))
        let art = try TVBezelArtwork(bezel: bezel)
        XCTAssertNotNil(art.image(pixelWidth: 640))
        XCTAssertEqual(art.tubeRect, CGRect(x: 456, y: 162, width: 1008, height: 756))
    }
}
