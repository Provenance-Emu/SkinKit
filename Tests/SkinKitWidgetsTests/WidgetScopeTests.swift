import XCTest
import SwiftUI
@testable import SkinKitWidgets

final class WidgetScopeTests: XCTestCase {
    func testScopeMigrationAndClassic() {
        XCTAssertEqual(ConsoleWidgetScope(stored: nil), .pause)
        XCTAssertEqual(ConsoleWidgetScope(stored: "future"), .pause)
        for scope in ConsoleWidgetScope.allCases {
            XCTAssertEqual(ConsoleWidgetScope(stored: scope.rawValue), scope)
            XCTAssertNil(scope.appStyle(nil))
            XCTAssertEqual(scope.usesPauseWidgets, scope != .general)
            for style in ConsoleStyle.allCases {
                XCTAssertEqual(scope.appStyle(style), scope == .app ? style : nil)
            }
        }
    }

    @MainActor func testWidgetGeometryIsOptIn() throws {
        for role in [ConsoleWidgetRole.card, .choice, .row, .readout] {
            for style in [nil, ConsoleStyle.bubble2000, .workbench, .atomicviolet] {
                let label = Color.red.frame(width: 60, height: 20)
                    .consoleWidget(role).environment(\.appConsoleStyle, style)
                let size = try XCTUnwrap(ImageRenderer(content: label).cgImage)
                if style == nil {
                    XCTAssertEqual(size.height, 20)
                    XCTAssertEqual(size.width, 60)
                } else {
                    XCTAssertGreaterThan(size.height, 20)
                }
            }
        }
    }

    #if os(iOS)
    @MainActor func testCompactTilesKeepHitAreaAndRespectAccessibilitySizes() throws {
        func height(_ size: UserInterfaceSizeClass, _ type: DynamicTypeSize) throws -> Int {
            let tile = ConsoleTile(.aqua, "Display", icon: "display").frame(width: 180)
                .environment(\.verticalSizeClass, size)
                .environment(\.dynamicTypeSize, type)
            return try XCTUnwrap(ImageRenderer(content: tile).cgImage).height
        }
        let compact = try height(.compact, .large)
        XCTAssertGreaterThanOrEqual(compact, 44)
        XCTAssertLessThan(compact, try height(.regular, .large))
        XCTAssertGreaterThan(try height(.compact, .accessibility2), compact)
    }
    #endif

    @MainActor func testAquaBarFillsWidePanelAndRetainsTouchTarget() throws {
        let bar = ConsoleBelt(.aqua, name: "Pause", onClose: {})
        let renderer = ImageRenderer(content: bar)
        renderer.proposedSize = ProposedViewSize(width: 760, height: nil)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        XCTAssertEqual(image.width, 760)
        XCTAssertGreaterThanOrEqual(image.height, 44)
        let button = try XCTUnwrap(ImageRenderer(content: ConsoleCloseLabel(.aqua)).cgImage)
        XCTAssertGreaterThanOrEqual(button.width, 44)
        XCTAssertGreaterThanOrEqual(button.height, 44)
    }

    @MainActor func testNavigationBarReplacesOnlyWindowBelts() throws {
        func height(_ style: ConsoleStyle, hasToolbar: Bool) throws -> Int {
            let screen = Color.clear.frame(width: 320, height: 110)
                .consoleScreen("Settings", hasToolbar: hasToolbar)
                .environment(\.appConsoleStyle, style)
            return try XCTUnwrap(ImageRenderer(content: screen).cgImage).height
        }
        for style in ConsoleStyle.allCases {
            let original = try height(style, hasToolbar: false)
            let inNavigation = try height(style, hasToolbar: true)
            if style.usesWindowToolbar {
                XCTAssertLessThan(inNavigation, original)
            } else {
                XCTAssertEqual(inNavigation, original)
            }
        }
    }
}
