import SwiftUI
import SkinKit2Core
import SkinKitWidgetCore

extension WidgetTheme {
    public static let walnut76 = console("walnut76", "Walnut 76", shell: "#48291C",
        face: .roundedRect(radius: 6), finish: .material(.plasticGrain, intensity: 0.65),
        palette: [.surface: .rgb(0x28241f), .text: .rgb(0xffefd3), .selection: .rgb(0x674126),
                  .accent: .rgb(0xca9a59), .focus: .rgb(0xffb32e), .primary: .rgb(0xffe6b6),
                  .onPrimary: .rgb(0x321f15), .destructive: .rgb(0xff9876), .muted: .rgb(0xc2afa2)])

    public static let studioRGB = console("studiorgb", "Studio RGB", shell: "#121517",
        face: .rectangle, finish: .material(.crt, intensity: 0.12),
        palette: [.surface: .rgb(0x22282c), .text: .rgb(0xf1f4f2), .selection: .rgb(0x124737),
                  .accent: .rgb(0x76848c), .focus: .rgb(0x32f8ae), .primary: .rgb(0xe4ece8),
                  .onPrimary: .rgb(0x111516), .destructive: .rgb(0xff857e), .muted: .rgb(0xabb7bb)])

    public static let atomicViolet = console("atomicviolet", "Atomic Violet", shell: "#492079",
        face: .roundedRect(radius: 22), finish: .material(.gloss, intensity: 0.64),
        palette: [.surface: .rgb(0x371a63), .text: .rgb(0xfff6ff), .selection: .rgb(0x722a91),
                  .accent: .rgb(0xc09afa), .focus: .rgb(0xffef45), .primary: .rgb(0x54f3d4),
                  .onPrimary: .rgb(0x211145), .destructive: .rgb(0xff9acb), .muted: .rgb(0xcdbae3)])

    public static let aquaGT = console("aquagt", "Aqua GT", shell: "#CBD3DD",
        face: .roundedRect(radius: 12), finish: .material(.gloss, intensity: 0.94),
        palette: [.surface: .rgb(0xc7eaff), .text: .rgb(0x042a50), .selection: .rgb(0x61cafe),
                  .accent: .rgb(0x26608b), .focus: .rgb(0x001e49), .primary: .rgb(0x0054a2),
                  .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x98183a), .muted: .rgb(0x425769)])

    public static let woodgrain = console("woodgrain", "Woodgrain", shell: "#9c552a",
        face: .roundedRect(radius: 8), finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0x462b20), .text: .rgb(0xfff2cf), .selection: .rgb(0x27170f),
                  .accent: .rgb(0xffd58a), .focus: .rgb(0xffd58a), .primary: .rgb(0xfbd483),
                  .onPrimary: .rgb(0x111111), .destructive: .rgb(0xffab99), .muted: .rgb(0xe6d4c1)])

    public static let win31 = console("win31", "Program Manager 3.1", shell: "#e9e9e9",
        face: .rectangle, finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0xffffff), .text: .rgb(0x111111), .selection: .rgb(0xe1e1e1),
                  .accent: .rgb(0x000080), .focus: .rgb(0x000080), .primary: .rgb(0x000080),
                  .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x9b0000), .muted: .rgb(0x404040)])

    public static let win98 = console("win98", "Desktop 95/98", shell: "#c0c0c0",
        face: .rectangle, finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0xcccccc), .text: .rgb(0x101010), .selection: .rgb(0xbbbbbb),
                  .accent: .rgb(0x000080), .focus: .rgb(0x000080), .primary: .rgb(0x000080),
                  .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x820000), .muted: .rgb(0x404040)])

    public static let starship = console("starship", "Enterprise Console", shell: "#090810",
        face: .roundedRect(radius: 8), finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0x211c2c), .text: .rgb(0xffe4bd), .selection: .rgb(0x15111b),
                  .accent: .rgb(0xffb261), .focus: .rgb(0xffb261), .primary: .rgb(0xffbe72),
                  .onPrimary: .rgb(0x111111), .destructive: .rgb(0xff8787), .muted: .rgb(0xe6d4c1)])

    public static let aqua = console("aqua", "Aqua Desktop", shell: "#ffffff",
        face: .roundedRect(radius: 8), finish: .material(.gloss, intensity: 0.4),
        palette: [.surface: .rgb(0xffffff), .text: .rgb(0x162339), .selection: .rgb(0xcacfd8),
                  .accent: .rgb(0x005499), .focus: .rgb(0x005499), .primary: .rgb(0x9ddaff),
                  .onPrimary: .rgb(0x111111), .destructive: .rgb(0x972128), .muted: .rgb(0x404040)])

    public static let nextstep = console("nextstep", "NeXT Desktop", shell: "#999999",
        face: .rectangle, finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0xc3c3c3), .text: .rgb(0x101010), .selection: .rgb(0xa7a7a7),
                  .accent: .rgb(0x202020), .focus: .rgb(0x202020), .primary: .rgb(0x303030),
                  .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x770000), .muted: .rgb(0x404040)])

    public static let platinum = console("platinum", "Platinum 8/9", shell: "#dddddd",
        face: .roundedRect(radius: 8), finish: .material(.plasticGrain, intensity: 0.4),
        palette: [.surface: .rgb(0xeeeeee), .text: .rgb(0x151515), .selection: .rgb(0xc6c6c6),
                  .accent: .rgb(0x3d387c), .focus: .rgb(0x3d387c), .primary: .rgb(0x52549a),
                  .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x8a0010), .muted: .rgb(0x404040)])

    private static func console(_ id: String, _ name: String, shell: String, face: WidgetFace,
                                finish: WidgetProperty, palette: [WidgetToken: Skin2Color]) -> WidgetTheme {
        let studio = id == "studiorgb"
        let walnut = id == "walnut76"
        func key(_ role: WidgetRole) -> WidgetDefinition {
            let light = role == .primaryButton || role == .badge
            let focus = studio && role != .destructiveButton
                ? When(.focused) {
                    Fill(.token(.primary))
                    Ink(.token(.onPrimary))
                    Ring(.token(.focus), width: 3)
                }
                : When(.focused) { Ring(.token(.focus), width: walnut ? 4 : 3) }
            return Widget(role) {
                Face(role == .badge && !studio ? .capsule : face)
                Fill(.token(light ? .primary : .surface))
                Ink(.token(light ? .onPrimary : role == .destructiveButton ? .destructive : .text))
                finish
                Ring(.token(.accent), width: 1)
                When(.selected) { Ink(.token(.text)) }
                focus
                When(.pressed) { OffsetY(walnut ? 2 : 1) }
                When(.disabled) { Fill(.token(.surface)) }
            }
        }
        do {
            let document = try WidgetStyleDocument(id: "org.provenance." + id, name: name) {
                Widget(.panel) {
                    Face(face)
                    Fill(.hex(shell))
                    Ring(.token(.accent), width: 2)
                    WidgetProperty.material(id == "aquagt" ? .brushedMetal : .plasticGrain, intensity: 0.6)
                }
                key(.primaryButton)
                key(.secondaryButton)
                key(.actionTile)
                key(.destructiveButton)
                key(.tab)
                key(.badge)
            }
            return WidgetTheme(document: document, palette: palette)
        } catch {
            preconditionFailure("Invalid built-in theme: \(error)")
        }
    }
}

/// Decorative header detail. Hosts can omit it when the title needs the space.
public struct ConsoleTrim: View {
    private let theme: WidgetTheme
    public init(_ theme: WidgetTheme) { self.theme = theme }

    public var body: some View {
        trim.accessibilityHidden(true).allowsHitTesting(false)
    }

    @ViewBuilder var trim: some View {
        switch theme.document.id {
        case "org.provenance.studiorgb":
            HStack(spacing: 2) {
                ForEach([Color.white, .yellow, .cyan, .green, .pink, .red, .blue], id: \.self) { color in
                    color.frame(width: 11, height: 9)
                }
            }
        case "org.provenance.atomicviolet":
            HStack(spacing: 5) {
                ForEach(0..<8) { _ in
                    Capsule().fill(Color.black.opacity(0.54)).frame(width: 4, height: 13)
                        .shadow(color: .white.opacity(0.42), radius: 0, y: 1)
                }
            }.transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.35, d: 1, tx: 2, ty: 0))
        case "org.provenance.aquagt":
            HStack(spacing: 4) {
                ForEach(0..<6) { i in
                    Rectangle().fill(Color(red: 0.01, green: 0.2, blue: 0.42).opacity(1 - Double(i) * 0.14))
                        .frame(width: 9, height: 11)
                }
            }.transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.35, d: 1, tx: 2, ty: 0))
        case "org.provenance.walnut76":
            HStack(spacing: 5) {
                Capsule().fill(.linearGradient(colors: [.orange, .yellow, .brown], startPoint: .top, endPoint: .bottom))
                    .frame(width: 24, height: 6).shadow(color: .orange, radius: 4)
                ForEach(0..<3) { _ in Capsule().fill(.black.opacity(0.55)).frame(width: 15, height: 6) }
            }
        default: EmptyView()
        }
    }
}

extension WidgetTheme {
    /// Use symbol names, independent of the localized action title.
    func discTint(for symbol: String) -> Color? {
        guard document.id == "org.provenance.atomicviolet" else { return nil }
        if symbol.contains("arrow.down") || symbol.contains("save") { return .mint }
        if symbol.contains("clock") || symbol.contains("arrow.up") { return .orange }
        if symbol.contains("gamecontroller") || symbol.contains("dpad") { return .pink }
        return .cyan
    }
}

extension View {
    /// Keep the original icon slot and button hit area. Only Atomic Violet adds a disc.
    @ViewBuilder public func consoleIcon(_ symbol: String, theme: WidgetTheme?, diameter: CGFloat) -> some View {
        if let tint = theme?.discTint(for: symbol) {
            self.foregroundStyle(Color(red: 0.12, green: 0.03, blue: 0.22))
                .background {
                    Circle().fill(tint.gradient)
                        .frame(width: diameter, height: diameter)
                        .shadow(color: .black.opacity(0.5), radius: 1, y: 2)
                        .allowsHitTesting(false)
                }
        } else {
            self
        }
    }
}
