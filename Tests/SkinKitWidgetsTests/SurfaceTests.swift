import SkinKitWidgetCore
import SkinKit2Core
@testable import SkinKitWidgets
import SkinKitBezels
import XCTest
import SwiftUI

final class SurfaceTests: XCTestCase {
    @MainActor
    func testTileAdaptsToTextSizeAndKeepsTouchTarget() throws {
        func measure(_ size: DynamicTypeSize, height: CGFloat) throws -> Int {
            let tile = ConsoleTile(.workbench, "Memory Cards", icon: "memorychip", value: "Slot 3", height: height)
                .frame(width: 104).environment(\.dynamicTypeSize, size)
            let renderer = ImageRenderer(content: tile)
            renderer.scale = 1
            return try XCTUnwrap(renderer.cgImage).height
        }
        XCTAssertGreaterThanOrEqual(try measure(.large, height: 30), 44)
        XCTAssertGreaterThan(try measure(.accessibility5, height: 72), try measure(.large, height: 72))
    }

    func testAppearanceRoundTripAndFallback() throws {
        let appearance = try WidgetAppearance(light: WidgetPalette([.surface: "#FAFAFA"]),
                                              dark: WidgetPalette([.surface: "#101010"]), font: .serif)
        let document = try WidgetStyleDocument(format: .widgets2, id: "test.dual", name: "Dual", appearance: appearance) {
            Widget(.actionTile) { Fill(.token(.surface)) }
        }
        let json = try document.exportJSON()
        let decoded = try WidgetStyleDocument.importJSON(json)
        XCTAssertEqual(document, decoded)
        let theme = WidgetTheme(document: decoded, palette: WidgetTheme.workbench.palette)
        XCTAssertEqual(theme.resolved(for: .light).palette[.surface], .rgb(0xfafafa))
        XCTAssertEqual(theme.resolved(for: .dark).palette[.surface], .rgb(0x101010))
        XCTAssertEqual(theme.resolved(for: .dark).palette[.accent], theme.palette[.accent])
        let text = String(decoding: json, as: UTF8.self)
        for (key, bad) in [("serif", "https://example.org/font"), ("#101010", "red"),
                           ("surface", "unknown"), ("widgets/2", "widgets/1"), ("light", "daylight")] {
            XCTAssertThrowsError(try WidgetStyleDocument.importJSON(Data(text.replacingOccurrences(of: key, with: bad).utf8)))
        }
    }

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
                       ["afterglow", "walnut76", "workbench", "studioRGB", "atomicViolet", "aquaGT", "bubble2000", "woodgrain", "win31", "win98", "starship", "aqua", "nextstep", "platinum"])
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

    func testMissingFontFallsBack() throws {
        let appearance = try WidgetAppearance(font: .monospaced, fontName: WidgetFontName("Missing-Example-1234"))
        let doc = try WidgetStyleDocument(format: .widgets3, id: "test.font", name: "Font", appearance: appearance) {
            Widget(.actionTile) { Fill(.token(.surface)) }
        }
        let theme = WidgetTheme(document: doc, palette: [:])
        XCTAssertNil(theme.registeredFont)
        XCTAssertEqual(theme.widgetFont(size: 16), Font.system(size: 16, weight: .regular, design: .monospaced))
    }

    func testBareColoredGlyphsContrastWithBothKeyStops() {
        for style in [ConsoleStyle.afterglow, .starship] {
            for scheme in [ColorScheme.light, .dark] {
                for symbol in ["clock", "camera", "gamecontroller", "memorychip", "record", "arrow.clockwise", "star"] {
                    let glyph = Skin2Color.rgb(style.glyphRGB(symbol, scheme: scheme))
                    for fill in style.colors(for: scheme)[4...5] {
                        XCTAssertGreaterThanOrEqual(glyph.contrast(with: .rgb(fill)), 3, symbol)
                    }
                }
            }
        }
    }

    @MainActor
    func testWindowHasAnIdealHeight() throws {
        let window = ConsoleWindow(.bubble2000, image: Image(systemName: "tv"), accessibilityLabel: "Paused")
            .frame(width: 300).fixedSize(horizontal: false, vertical: true)
        let image = try XCTUnwrap(ImageRenderer(content: window).cgImage)
        XCTAssertGreaterThanOrEqual(image.height, 120)
    }

    func testAllConsoleVariants() throws {
        XCTAssertEqual(ConsoleStyle.allCases.count, 14)
        for style in ConsoleStyle.allCases {
            let theme = style.theme
            XCTAssertEqual(theme.palette, theme.resolved(for: style.dark ? .dark : .light).palette)
            let light = try XCTUnwrap(theme.document.appearance?.light)
            let dark = try XCTUnwrap(theme.document.appearance?.dark)
            XCTAssertNotEqual(light, dark, style.rawValue)
            for scheme in [ColorScheme.light, .dark] {
                let colors = style.colors(for: scheme)
                let resolved = theme.resolved(for: scheme)
                XCTAssertEqual(resolved.palette[.text], .rgb(colors[0]))
                XCTAssertEqual(resolved.palette[.surface], .rgb(colors[4]))
                XCTAssertEqual(resolved.palette[.destructive], .rgb(colors[8]))
                XCTAssertEqual(resolved.palette.count, WidgetToken.allCases.count)
            }
        }
    }

    func testReferenceMatrix() throws {
        for theme in ConsoleStyle.allCases.flatMap({ [$0.theme, $0.theme.resolved(for: .light), $0.theme.resolved(for: .dark)] }) {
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

extension SurfaceTests {
    @MainActor
    func testPauseWindowAndControlsAcrossAppearances() throws {
        for style in ConsoleStyle.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let view = VStack {
                    ConsoleWindow(style, image: Image(systemName: "gamecontroller")).frame(height: 125)
                    ConsoleBelt(style, name: "iFly")
                    HStack {
                        ConsoleChoice(style, "1×", selected: true)
                        ConsoleChoice(style, "2×")
                    }
                    Toggle("Save on quit", isOn: .constant(true)).toggleStyle(.skinKit)
                }
                .padding(14).frame(width: 320).consolePanel(style)
                .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                let result = try XCTUnwrap(renderer.cgImage, style.rawValue)
                XCTAssertEqual(result.width, 320)
                XCTAssertGreaterThanOrEqual(result.height, 125 + 44 + 44)
            }
        }
    }
}

extension SurfaceTests {
    @MainActor
    func testSettingsSurfacesFollowHostAppearance() throws {
        XCTAssertNil(EnvironmentValues().consoleSettingsStyle)
        for style in ConsoleStyle.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let view = VStack {
                    ConsoleSearchField(style, text: .constant("Pad")) { Text("Pad") }
                    HStack {
                        ConsoleSwitchFace(style, isOn: false)
                        ConsoleSwitchFace(style, isOn: true)
                    }.consoleSettingsGroup(style)
                }
                .frame(width: 320)
                .consoleSettings(style)
                .environment(\.colorScheme, scheme)
                let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
                XCTAssertEqual(image.width, 320)
                XCTAssertGreaterThanOrEqual(image.height, 88)
            }
        }
    }
}

extension SurfaceTests {
    @MainActor
    func testClassicDestinationClearsInheritedSettings() throws {
        struct Probe: View {
            @Environment(\.consoleSettingsStyle) var style
            @Environment(\.suppliedWidgetTheme) var theme

            var body: some View {
                Color.red.frame(width: style == nil && theme == nil ? 10 : 20, height: 10)
            }
        }

        let destination = Probe().consoleSettings(nil).consoleSettings(.workbench)
        let list = Probe().consoleSettingsList(nil).consoleSettings(.workbench)
        XCTAssertEqual(try XCTUnwrap(ImageRenderer(content: destination).cgImage).width, 10)
        XCTAssertEqual(try XCTUnwrap(ImageRenderer(content: list).cgImage).width, 10)
        XCTAssertEqual(try XCTUnwrap(ImageRenderer(content: Probe().consoleSettings(.workbench)).cgImage).width, 20)
    }

    @MainActor
    func testClassicDestinationPreservesHostColorsAndWidgetTheme() throws {
        struct Swatches: View {
            @Environment(\.skinKitWidgetTheme) var theme

            var body: some View {
                HStack(spacing: 0) {
                    Rectangle().fill(.foreground)
                    Rectangle().fill(.tint)
                    Rectangle().fill(theme.color(.accent))
                }.frame(width: 96, height: 20)
            }
        }

        func pixels(_ view: some View) throws -> Data {
            let content = view.foregroundStyle(.purple).tint(.green)
                .environment(\.skinKitWidgetTheme, .bubble2000)
            let image = try XCTUnwrap(ImageRenderer(content: content).cgImage)
            return try XCTUnwrap(image.dataProvider?.data) as Data
        }

        let host = try pixels(Swatches())
        XCTAssertNotEqual(try pixels(Swatches().consoleSettings(.workbench)), host)
        let classic = Swatches().consoleSettings(nil).consoleSettings(.afterglow).consoleSettings(.workbench)
        XCTAssertEqual(try pixels(classic), host)
    }

    @MainActor
    func testClassicToggleKeepsHostStyleInsideConsoleList() throws {
        struct HostToggle: ToggleStyle {
            func makeBody(configuration: Configuration) -> some View {
                Color.green.frame(width: 18, height: 12)
            }
        }

        let view = Toggle("Test", isOn: .constant(true))
            .consoleSettings(nil)
            .consoleSettingsList(.workbench)
            .toggleStyle(HostToggle())
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        #if os(tvOS)
        XCTAssertEqual(try XCTUnwrap(renderer.cgImage).width, 18 + 48)
        #else
        XCTAssertEqual(try XCTUnwrap(renderer.cgImage).width, 18)
        #endif
    }
}
