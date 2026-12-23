import CoreText
import SkinKitWidgetCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension WidgetTheme {
    // Core Text substitutes a different face for unknown names. Check the result
    // before handing a name to SwiftUI so the authored fallback wins.
    static func resolveFont(_ requested: WidgetFontName?) -> String? {
        guard let name = requested?.value else { return nil }
        let face = CTFontCreateWithName(name as CFString, 14, nil)
        return CTFontCopyPostScriptName(face) as String == name ? name : nil
    }

    /// Size is already scaled by the caller, usually with @ScaledMetric.
    public func widgetFont(size: CGFloat, weight: Font.Weight = .regular,
                           design: Font.Design = .default) -> Font {
        if let name = registeredFont { return .custom(name, fixedSize: size).weight(weight) }
        return .system(size: size, weight: weight, design: document.appearance?.font?.design ?? design)
    }
}

struct WidgetTypography: ViewModifier {
    @Environment(\.skinKitWidgetTheme) private var theme

    @Environment(\.font) private var inheritedFont

    // SwiftUI scales a relative font from the platform's standard body size.
    private var bodySize: CGFloat {
        #if canImport(UIKit)
        let standard = UITraitCollection(preferredContentSizeCategory: .large)
        return UIFont.preferredFont(forTextStyle: .body, compatibleWith: standard).pointSize
        #else
        return NSFont.preferredFont(forTextStyle: .body).pointSize
        #endif
    }

    @ViewBuilder func body(content: Content) -> some View {
        // SwiftUI does not expose an inherited Font's size or weight. Preserve
        // explicit host typography. Only unstyled labels use the body default.
        if inheritedFont == nil, let name = theme.registeredFont {
            content.font(.custom(name, size: bodySize, relativeTo: .body))
        } else if let design = theme.document.appearance?.font {
            content.fontDesign(design.design)
        } else {
            content
        }
    }
}
