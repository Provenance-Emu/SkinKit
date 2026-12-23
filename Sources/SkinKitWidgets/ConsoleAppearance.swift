import SwiftUI
import SkinKitWidgetCore
import SkinKit2Core
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension ConsoleStyle {
    // Keep the original paint in its native scheme. Each companion uses a
    // separate housing and key ramp so the key edges remain visible.
    func colors(for scheme: ColorScheme) -> [Int] {
        guard (scheme == .dark) != dark else { return colors }
        switch self {
        case .afterglow: return [0x271733,0x006573,0xfff4ff,0xe2d6f6,0xffffff,0xede5fc,0x61eaf4,0x95baff,0x961148]
        case .walnut76: return [0x312117,0x7b3700,0xf4e6c9,0xdbc49c,0xfff7e6,0xead9b8,0xffab54,0xec752b,0x871f14]
        case .studiorgb: return [0x0d251c,0x005733,0xe4eee9,0xcadad4,0xf9fffa,0xe1ede6,0x9efda5,0x90fca1,0x901b21]
        case .atomicviolet: return [0x2c1746,0x512084,0xf9efff,0xdcc6fa,0xfffaff,0xe9dafa,0xffea85,0xffb844,0x8b1040]
        case .woodgrain: return [0x351e0d,0x683000,0xf8dbaa,0xe7b979,0xffedd3,0xf6d39d,0xfbd483,0xdca855,0x780c00]
        case .starship: return [0x281b33,0x7f3800,0xfff5db,0xe8d8fd,0xfffaf0,0xf8e5da,0xffbe72,0xf79c54,0x901129]
        case .workbench: return [0xfff9ef,0x99c9ff,0x33312c,0x24221e,0x494842,0x363530,0x164bc0,0x1039a5,0xffaa91]
        case .aquagt: return [0xf2fbff,0x8edcff,0x173958,0x071629,0x235079,0x102d50,0x065f98,0x003c80,0xffb1b9]
        case .bubble2000: return [0xf3ffff,0x81ecf6,0x0b3840,0x062127,0x155361,0x0b3b4a,0x006679,0x00485c,0xffb1ca]
        case .win31: return [0xffffff,0xadcaff,0x282830,0x181820,0x44444a,0x33333a,0x000080,0x000080,0xffaeae]
        case .win98: return [0xf7ffff,0xa4d6ff,0x094a4a,0x013838,0x424849,0x303536,0x000080,0x005b77,0xffb0ad]
        case .aqua: return [0xf4fbff,0x92cfff,0x303c50,0x111b2b,0x374c65,0x213149,0x9ddaff,0x65baff,0xffadb3]
        case .nextstep: return [0xf6f6f6,0xb5d6ff,0x303030,0x171717,0x484848,0x343434,0x303030,0x050505,0xffaaa0]
        case .platinum: return [0xfffaff,0xcdc3ff,0x393742,0x24222c,0x4d4b58,0x34323d,0x52549a,0x302f72,0xffadb9]
        }
    }

    // Public Color properties are also used by host-drawn labels outside a tile.
    func adaptive(_ index: Int) -> Color {
        let light = colors(for: .light)[index], night = colors(for: .dark)[index]
        #if canImport(UIKit)
        return Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? night : light
            return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
        #else
        return Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : light
            return NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
        #endif
    }

    func appearance() throws -> WidgetAppearance {
        func palette(_ scheme: ColorScheme) throws -> WidgetPalette {
            let c = colors(for: scheme)
            let tokens: [WidgetToken: Int] = [
                .surface: c[4], .text: c[0], .selection: c[5], .accent: c[1], .focus: c[1],
                .primary: self == .aquagt ? 0x0054a2 : self == .aqua ? 0x82cfff : c[7],
                .onPrimary: darkPrimary ? 0xffffff : 0x161324, .destructive: c[8],
                .muted: scheme == .dark ? 0xd7dee4 : 0x35313e
            ]
            return try WidgetPalette(tokens.mapValues { String(format: "#%06X", $0) })
        }
        return try WidgetAppearance(light: palette(.light), dark: palette(.dark))
    }
}
