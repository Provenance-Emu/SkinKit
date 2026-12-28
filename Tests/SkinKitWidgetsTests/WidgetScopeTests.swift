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
        for role in [ConsoleWidgetRole.card, .choice, .row] {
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
}
