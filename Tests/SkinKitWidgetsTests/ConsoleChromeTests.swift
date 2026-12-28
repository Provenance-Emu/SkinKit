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
