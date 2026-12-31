import SwiftUI
import XCTest
@testable import SkinKitWidgets

final class ConsoleChromeTests: XCTestCase {
    @MainActor
    func testNavigationPreservesStandardSizeAndProvidesThemedTouchTargets() throws {
        for style in [nil] + ConsoleStyle.allCases.map(Optional.some) {
            for selected in [false, true] {
                let key = Color.clear.frame(width: 90, height: 20)
                    .consoleNavigationKey(selected: selected)
                    .environment(\.appConsoleStyle, style)
                let renderer = ImageRenderer(content: key)
                renderer.scale = 1
                let image = try XCTUnwrap(renderer.cgImage)
                XCTAssertEqual(image.height, style == nil ? 20 : 44)
            }
        }
    }

    @MainActor
    func testDialogMaterialDoesNotChangeLayout() throws {
        for style in ConsoleStyle.allCases {
            let panel = Text("Cancel").frame(width: 190, height: 80)
                .consoleDialogPanel().environment(\.appConsoleStyle, style)
            let renderer = ImageRenderer(content: panel)
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(image.width, 190)
            XCTAssertEqual(image.height, 80)
        }
    }
}

extension ConsoleChromeTests {
    @MainActor
    func testFramedScreenFitsCompactBoundsAcrossStyles() throws {
        for style in ConsoleStyle.allCases {
            let screen = VStack {
                Text("Library").consoleSectionLabel()
                Text("Recent games").consoleWidget(.card)
                Text("Done").consoleToolLabel()
            }
            .consoleScreen("Provenance")
            .environment(\.appConsoleStyle, style)
            .frame(width: 320, height: 280)
            let renderer = ImageRenderer(content: screen)
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(image.width, 320)
            XCTAssertEqual(image.height, 280)
        }
    }

    @MainActor
    func testScreenWithoutAppWidgetsPreservesIntrinsicSize() throws {
        let label = Color.clear.frame(width: 90, height: 20)
            .consoleSectionLabel().consoleToolLabel().consoleScreen("iCube")
        let renderer = ImageRenderer(content: label)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        XCTAssertEqual(image.width, 90)
        XCTAssertEqual(image.height, 20)
    }

    @MainActor
    func testScreenWithoutAppWidgetsPreservesDrawingOutsideLayoutBounds() throws {
        func pixels(_ view: some View) throws -> Data {
            let renderer = ImageRenderer(content: view.padding(16).background(Color.white))
            renderer.scale = 1
            return try XCTUnwrap(renderer.cgImage?.dataProvider?.data) as Data
        }
        let card = Color.white.frame(width: 64, height: 36)
            .shadow(color: .black, radius: 6, y: 4)
            .overlay(alignment: .trailing) { Color.blue.frame(width: 12, height: 12).offset(x: 6) }
        XCTAssertEqual(try pixels(card.consoleScreen("Library")), try pixels(card))
    }
}

extension ConsoleChromeTests {
    @MainActor
    func testLibraryDockKeepsHostFallbackAndMinimumHitTarget() throws {
        for style in [nil] + ConsoleStyle.allCases.map(Optional.some) {
            let label = Text("All").font(.caption)
                .consoleDockItem(style, selected: true) { $0.frame(width: 75, height: 30) }
                .consoleDock(style) { $0 }
            let image = try XCTUnwrap(ImageRenderer(content: label).cgImage)
            if style != nil {
                XCTAssertGreaterThanOrEqual(image.height, 44)
                XCTAssertGreaterThanOrEqual(image.width, 44)
            } else {
                XCTAssertEqual(image.height, 30)
                XCTAssertEqual(image.width, 75)
            }
        }
    }

    @MainActor
    func testTitleReservationUsesTheActualTitleFont() throws {
        func renderedHeight(_ view: some View) throws -> Int {
            try XCTUnwrap(ImageRenderer(content: view.frame(width: 165)).cgImage).height
        }
        for size in [DynamicTypeSize.large, .accessibility2] {
            for font in [Font.caption2, .body, .largeTitle] {
                let text = Text("Go").font(font)
                let label = text.consoleGameTitle().dynamicTypeSize(size)
                let reference = text.lineLimit(2, reservesSpace: true).dynamicTypeSize(size)
                XCTAssertEqual(try renderedHeight(label), try renderedHeight(reference), accuracy: 1)
            }
        }
    }

    @MainActor
    func testGameTitlesReserveTwoLinesAndGrowForLongNames() throws {
        func height(_ title: String, _ size: DynamicTypeSize) throws -> Int {
            let label = Text(title).font(.caption).consoleGameTitle()
                .frame(width: 110).environment(\.dynamicTypeSize, size)
            return try XCTUnwrap(ImageRenderer(content: label).cgImage).height
        }
        for size in [DynamicTypeSize.large, .accessibility2] {
            let short = try height("Arc", size)
            // A forced newline can round the final baseline up by one rendered pixel.
            XCTAssertEqual(short, try height("Arc\nII", size), accuracy: 1)
            XCTAssertGreaterThan(try height("The collected adventures of a very long game title on a narrow shelf", size), short)
        }
    }
}

#if os(iOS)
import UIKit

extension ConsoleChromeTests {
    @MainActor
    func testAquaNavigationRestoresNormalAndCompactBars() {
        let bar = UINavigationBar()
        let owner = ObjectIdentifier(bar)
        let original = bar.standardAppearance.backgroundImage
        let compact = bar.compactAppearance?.backgroundImage
        BarTheme.attach(bar, owner: owner, style: .aqua)
        XCTAssertNotNil(bar.standardAppearance.backgroundImage)
        XCTAssertNotNil(bar.compactAppearance?.backgroundImage)
        XCTAssertNotNil(bar.scrollEdgeAppearance?.backgroundImage)
        XCTAssertNotNil(bar.compactScrollEdgeAppearance?.backgroundImage)
        BarTheme.detach(bar, owner: owner)
        XCTAssertEqual(bar.standardAppearance.backgroundImage, original)
        XCTAssertEqual(bar.compactAppearance?.backgroundImage, compact)
    }

    @MainActor
    func testSharedTabBarRestoresRemainingStyleAndKeepsScrollEdgeLayout() {
        let bar = UITabBar()
        let first = UIView(), second = UIView()
        let standard = UITabBarAppearance(), edge = UITabBarAppearance()
        standard.stackedItemSpacing = 8
        edge.stackedItemSpacing = 28
        bar.standardAppearance = standard
        bar.scrollEdgeAppearance = edge
        // Reapplying a style builds a new dynamic provider. Compare the actual
        // colors it supplies in both appearances, independently of its identity.
        func tints(_ color: UIColor?) -> [UIColor?] {
            [UIUserInterfaceStyle.light, .dark].map {
                color?.resolvedColor(with: UITraitCollection(userInterfaceStyle: $0))
            }
        }
        let original = tints(bar.tintColor)
        let walnut = tints(UIColor(ConsoleStyle.walnut76.accent))
        let workbench = tints(UIColor(ConsoleStyle.workbench.accent))
        XCTAssertNotEqual(walnut, workbench)
        BarTheme.attach(bar, owner: ObjectIdentifier(first), style: .walnut76)
        XCTAssertEqual(tints(bar.tintColor), walnut)
        BarTheme.attach(bar, owner: ObjectIdentifier(second), style: .workbench)
        XCTAssertEqual(tints(bar.tintColor), workbench)
        XCTAssertEqual(bar.standardAppearance.stackedItemSpacing, 8)
        XCTAssertEqual(bar.scrollEdgeAppearance?.stackedItemSpacing, 28)
        BarTheme.detach(bar, owner: ObjectIdentifier(second))
        XCTAssertEqual(tints(bar.tintColor), walnut)
        BarTheme.detach(bar, owner: ObjectIdentifier(first))
        XCTAssertEqual(tints(bar.tintColor), original)
        XCTAssertEqual(bar.scrollEdgeAppearance?.stackedItemSpacing, 28)
    }
}
#endif
