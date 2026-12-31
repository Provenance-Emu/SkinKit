import SwiftUI

/// Native controls use the same artwork whether hosted in a grid, a rail or a list.
public enum ConsoleStyle: String, CaseIterable, Sendable {
    case afterglow, walnut76, workbench, studiorgb, atomicviolet, aquagt, bubble2000
    case woodgrain, win31, win98, starship, aqua, nextstep, platinum

    public init?(_ theme: WidgetTheme?) {
        guard let id = theme?.document.id, id.hasPrefix("org.provenance.") else { return nil }
        self.init(rawValue: String(id.dropFirst("org.provenance.".count)))
    }

    public var theme: WidgetTheme {
        switch self {
        case .afterglow: .afterglow
        case .walnut76: .walnut76
        case .workbench: .workbench
        case .studiorgb: .studioRGB
        case .atomicviolet: .atomicViolet
        case .aquagt: .aquaGT
        case .bubble2000: .bubble2000
        case .woodgrain: .woodgrain
        case .win31: .win31
        case .win98: .win98
        case .starship: .starship
        case .aqua: .aqua
        case .nextstep: .nextstep
        case .platinum: .platinum
        }
    }

    public var dark: Bool { [.afterglow, .walnut76, .studiorgb, .atomicviolet, .woodgrain, .starship].contains(self) }
    public var ink: Color { adaptive(0) }
    /// The control surface paired with ink, including in native text entry fields.
    public var fieldBackground: Color { adaptive(4) }
    public var accent: Color { adaptive(1) }
    public var danger: Color { adaptive(8) }
    var darkPrimary: Bool { [.workbench, .aquagt, .bubble2000, .win31, .win98, .nextstep, .platinum].contains(self) }
    /// These styles put the window controls in the host's navigation bar.
    public var usesWindowToolbar: Bool { desktopBevel || self == .aqua || self == .workbench }
    var desktopBevel: Bool { [.win31, .win98, .nextstep, .platinum].contains(self) }
    public var list: Bool { self == .studiorgb }
    public var type: Font.Design {
        switch self {
        case .woodgrain: .serif
        case .studiorgb, .workbench, .win31: .monospaced
        case .atomicviolet, .bubble2000, .starship: .rounded
        default: .default
        }
    }

    // Ink, accent, housing pair, key pair, primary pair and destructive ink.
    var colors: [Int] {
        switch self {
        case .woodgrain: [0xfff2cf,0xffd58a,0x703819,0x341b0f,0x462b20,0x27170f,0xfbd483,0xdca855,0xffab99]
        case .win31: [0x111111,0x000080,0xffffff,0xe2e2e2,0xffffff,0xe1e1e1,0x000080,0x000080,0x9b0000]
        case .win98: [0x101010,0x000080,0x9fceca,0x6ea3a4,0xcccccc,0xbbbbbb,0x000080,0x006a88,0x820000]
        case .starship: [0xffe4bd,0xffb261,0x090810,0x000000,0x211c2c,0x15111b,0xffbe72,0xf79c54,0xff8787]
        case .aqua: [0x162339,0x005499,0xffffff,0xd6dfe9,0xffffff,0xcacfd8,0x9ddaff,0x1475d1,0x972128]
        case .nextstep: [0x101010,0x202020,0x939393,0x757575,0xc3c3c3,0xa7a7a7,0x303030,0x050505,0x770000]
        case .platinum: [0x151515,0x3d387c,0xdddddd,0xbbbbbb,0xeeeeee,0xc6c6c6,0x52549a,0x302f72,0x8a0010]
        case .afterglow: [0xfff2ff,0x6deafa,0x271733,0x110d26,0x302044,0x1e1833,0x61eaf4,0x95baff,0xff90ba]
        case .walnut76: [0xfff1cd,0xffb45d,0x38342c,0x201f1b,0x49473d,0x33312c,0xffab54,0xec752b,0xffa482]
        case .workbench: [0x23201d,0x1646ad,0xd4cfbf,0xd4cfbf,0xebe8dc,0xf6f3e9,0x164bc0,0x1039a5,0x9c300b]
        case .studiorgb: [0xe5f4eb,0x8bfd95,0x12181a,0x101716,0x2d3335,0x252c2d,0x9efda5,0x90fca1,0xffa793]
        case .atomicviolet: [0xfff7ff,0xffebb6,0x7051aa,0x412977,0x503582,0x32205c,0xffea85,0xffb844,0xffd0e7]
        case .aquagt: [0x092b4f,0x005a99,0xe0f2ff,0xaec9df,0xfaffff,0xc3d7e7,0x61cfff,0x0061bb,0x9e2254]
        case .bubble2000: [0x102e41,0x00566c,0xeffafa,0xc4e4e9,0xffffff,0x91ced9,0x0089a4,0x00485c,0x90233d]
        }
    }

    func hex(_ value: Int) -> Color {
        Color(.sRGB, red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    func glyphRGB(_ icon: String, scheme: ColorScheme) -> Int {
        let groups = [(["clock","forward","speed","timer"],0x67e8fa),(["camera","photo","square.grid","stack"],0xffce62),
                      (["gamecontroller","dpad","info","network","gear"],0x9ebaff),(["arrow.down","memory","save"],0x70f1bc),
                      (["record","power","xmark"],0xff808e),(["arrow.clockwise","counterclockwise"],0xff90bb)]
        let index = groups.firstIndex { group in group.0.contains { icon.contains($0) } }
        if scheme == .light && (self == .afterglow || self == .starship) {
            let deep = [0x006074, 0x7a4600, 0x293e9f, 0x005f40, 0x992332, 0x8c1754]
            return index.map { deep[$0] } ?? 0x62308e
        }
        return index.map { groups[$0].1 } ?? 0xc3a4ff
    }

    fileprivate func group(_ icon: String, scheme: ColorScheme) -> Color {
        hex(glyphRGB(icon, scheme: scheme))
    }
}

public enum ConsoleKey: Sendable { case action, save, tab, resume, quit, secondary, badge }

public struct ConsoleHousing: View {
    @Environment(\.colorScheme) private var scheme
    let style: ConsoleStyle
    public init(_ style: ConsoleStyle) { self.style = style }

    public var body: some View {
        let colors = style.colors(for: scheme)
        LinearGradient(colors: [style.hex(colors[2]), style.hex(colors[3])], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    if style == .woodgrain {
                        for i in 0..<Int(size.height / 2) {
                            var grain = Path()
                            for x in stride(from: CGFloat.zero, through: size.width + 5, by: 5) {
                                let y = CGFloat(i * 2)
                                let ripple = sin(x / 39 + y / 13) * 2.5 + sin(x / 62 + y / 24) * 8 + cos(x / 17 + y / 8)
                                let knot = 20 * exp(-pow((x - 86) / 50, 2) - pow((y - 65) / 22, 2))
                                let point = CGPoint(x: x, y: y + ripple + knot)
                                if x == 0 { grain.move(to: point) } else { grain.addLine(to: point) }
                            }
                            context.stroke(grain, with: .color(i % 5 < 2 ? .orange.opacity(0.16) : .black.opacity(0.23)), lineWidth: 1)
                        }
                    }
                    if style == .atomicviolet || style == .aquagt || style == .aqua || style == .platinum {
                        let violet = style == .atomicviolet
                        for y in stride(from: violet ? -size.width : 0, to: size.height, by: violet ? 24 : 3) {
                            var line = Path()
                            line.move(to: CGPoint(x: 0, y: y))
                            line.addLine(to: CGPoint(x: size.width, y: y + (violet ? size.width : 0)))
                            context.stroke(line, with: .color(.white.opacity(violet ? 0.055 : 0.38)), lineWidth: 1)
                        }
                    }
                    if style == .walnut76 || style == .bubble2000 {
                        let wood = style == .walnut76
                        for x in [CGFloat.zero, size.width - 6] {
                            for y in stride(from: CGFloat.zero, to: size.height, by: 2) {
                                let color = style.hex(wood ? (Int(y) % 6 == 0 ? 0x623115 : 0x97552c) : (Int(y) % 4 == 0 ? 0x499ead : 0x95dfe9))
                                context.fill(Path(CGRect(x: x, y: y, width: 6, height: 2)), with: .color(color))
                            }
                        }
                    }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension ConsoleStyle {
    var titleBarColors: [Int] {
        switch self {
        case .woodgrain: [0x362319,0x1c130e]
        case .win31: [0x000080,0x000080]
        case .win98: [0x000080,0x006a88]
        case .starship: [0x000000,0x000000]
        case .nextstep: [0x282828,0x000000]
        case .platinum: [0xffffff,0xaaaaaa]
        case .aqua: [0xfdfdfd,0xb1bfce]
        case .walnut76: [0xf4e5be,0xa68d5b]
        case .workbench: [0x164bc0,0x164bc0]
        case .aquagt: [0x092b4f,0x0077a9]
        case .bubble2000: [0xefffff,0x70bfca]
        default: []
        }
    }

    /// Foreground for a title drawn over the window treatment in a custom header.
    public var titleBarInk: Color {
        if titleBarColors.isEmpty { return self == .afterglow ? danger : ink }
        return [.walnut76, .platinum, .aqua, .bubble2000].contains(self) ? .black : .white
    }
}

extension View {
    /// Reuse a window finish on an existing header without adding a second row.
    /// Clip only the background so focus rings, labels and menus can extend past it.
    public func consoleWindowHeader(_ style: ConsoleStyle?, topLeading: CGFloat = 0, topTrailing: CGFloat = 0) -> some View {
        background {
            if let style, !style.titleBarColors.isEmpty {
                LinearGradient(colors: style.titleBarColors.map(style.hex),
                               startPoint: style == .win98 ? .leading : .top,
                               endPoint: style == .win98 ? .trailing : .bottom)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: topLeading, topTrailingRadius: topTrailing))
                    .allowsHitTesting(false)
            }
        }
    }
}

/// The host's Button still handles dismissal, focus, shortcuts and confirmation.
public struct ConsoleCloseLabel: View {
    private let style: ConsoleStyle
    private let title: Text
    @Environment(\.isFocused) private var focused

    public init(_ style: ConsoleStyle, title: Text = Text("Close")) {
        self.style = style
        self.title = title
    }

    public var body: some View {
        #if os(tvOS)
        let diameter: CGFloat = 36
        #else
        let diameter: CGFloat = 20
        #endif
        let aqua = style == .aqua
        let face = RoundedRectangle(cornerRadius: aqua ? diameter / 2 : 2)
        Image(systemName: "xmark")
            .font(.system(size: diameter * 0.48, weight: .bold))
            .foregroundStyle(aqua ? Color(red: 0.38, green: 0.04, blue: 0.02) : .black)
            .frame(width: diameter, height: diameter)
            .background {
                face.fill(LinearGradient(colors: aqua ? [style.hex(0xffaaa1), style.hex(0xf55145), style.hex(0xff8476)] :
                    [.white, Color(white: 0.76)], startPoint: .top, endPoint: .bottom))
                face.strokeBorder(.black.opacity(0.48))
                if focused { face.inset(by: -3).strokeBorder(style.titleBarInk, lineWidth: 2) }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(title)
    }
}

public struct ConsoleBelt: View {
    private let style: ConsoleStyle
    private let name: String
    private let onClose: (() -> Void)?
    private let closeLabel: Text
    #if os(tvOS)
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 26
    #else
    @ScaledMetric(relativeTo: .caption) private var titleSize: CGFloat = 12
    #endif

    public init(_ style: ConsoleStyle, name: String, closeLabel: Text = Text("Close"), onClose: (() -> Void)? = nil) {
        self.style = style
        self.name = name
        self.onClose = onClose
        self.closeLabel = closeLabel
    }

    private var stripe: some View {
        Canvas { context, size in
            let color = style == .workbench || style == .aquagt ? Color.white : style == .afterglow ? style.danger : style.ink
            if style == .woodgrain {
                context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 54, height: 11), cornerRadius: 2), with: .color(.black))
                for x in stride(from: 3, to: 51, by: 5) {
                    context.fill(Path(CGRect(x: x, y: 3, width: 3, height: 5)), with: .color(x < 38 ? .green : .gray.opacity(0.45)))
                }
            } else if style == .starship {
                for (index, value) in [0xe58e6b, 0xb4a3ed, 0xffbe72].enumerated() {
                    context.fill(Path(roundedRect: CGRect(x: index * 20, y: 0, width: 18, height: 11), cornerRadius: 4), with: .color(style.hex(value)))
                }
            } else if style.desktopBevel {
                for y in [1,4,7,10] {
                    context.fill(Path(CGRect(x: 0, y: y, width: 58, height: 1)), with: .color(style == .platinum ? .black : .white))
                }
            } else if style == .studiorgb {
                for (i, bar) in [Color.white,.yellow,.cyan,.green,.pink,.red,.blue].enumerated() {
                    context.fill(Path(CGRect(x: CGFloat(i)*8, y: 1, width: 8, height: 9)), with: .color(bar))
                }
            } else if style == .walnut76 || style == .bubble2000 {
                for x in 0..<15 { for y in 0..<3 {
                    context.fill(Path(ellipseIn: CGRect(x: x*4, y: y*4, width: 2, height: 2)), with: .color(.black.opacity(0.65)))
                }}
            } else if style == .atomicviolet {
                context.fill(Path(roundedRect: CGRect(x: 0, y: 2, width: 60, height: 7), cornerRadius: 4), with: .color(style.hex(0x301952)))
            } else if style == .workbench {
                for y in [1,5,9] { context.fill(Path(CGRect(x: 0, y: y, width: 60, height: 1)), with: .color(color)) }
            } else {
                for x in stride(from: 2, through: 56, by: 8) {
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: 9))
                    line.addLine(to: CGPoint(x: x+4, y: 2))
                    context.stroke(line, with: .color(color), lineWidth: 5)
                }
            }
        }.frame(maxWidth: 60).frame(height: 11).clipped()
    }

    public var body: some View {
        let interactive = onClose != nil
        HStack {
            stripe.opacity(interactive || style == .aqua ? 0 : 1)
            Spacer(minLength: 2)
            Text(style.desktopBevel || style == .aqua ? name : "Ⅱ " + name.uppercased())
                .font(.system(size: titleSize, weight: .bold, design: style.type))
                .italic(!style.usesWindowToolbar).tracking(style.usesWindowToolbar ? 0 : 1.6).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            Spacer(minLength: 2)
            stripe.opacity(interactive || style == .aqua || style == .woodgrain ? 0 : 1)
        }
        .foregroundStyle(style.titleBarInk)
        .padding(.horizontal, interactive ? 48 : 12).frame(maxWidth: .infinity, minHeight: interactive ? 44 : 26)
        #if os(tvOS)
        .consoleWindowHeader(style, topLeading: style == .aqua ? 14 : 0, topTrailing: style == .aqua ? 14 : 0)
        #else
        .consoleWindowHeader(style)
        #endif
        .accessibilityHidden(true)
        .overlay(alignment: .leading) {
            if let onClose {
                Button(action: onClose) { ConsoleCloseLabel(style, title: closeLabel) }
                    .buttonStyle(.plain)
                    .padding(.leading, 4)
            }
        }
    }
}

private struct ConsoleFinish: ViewModifier {
    let style: ConsoleStyle
    let key: ConsoleKey
    let selected: Bool
    let cursor: Bool
    @Environment(\.isFocused) var focus
    @Environment(\.accessibilityReduceTransparency) var flat
    @Environment(\.colorSchemeContrast) var contrast
    @Environment(\.colorScheme) var scheme
    private var companion: Bool { (scheme == .dark) != style.dark }
    private var hot: Bool { focus || cursor }
    private var gel: Bool { style == .bubble2000 || style == .aquagt }
    private var strong: Bool { key == .resume || (key == .tab && selected) || (hot && gel) }

    private var paint: [Int] {
        let c = style.colors(for: scheme)
        if companion {
            if strong {
                if style == .atomicviolet && key == .tab { return [0x2b1b59] }
                return [c[6], c[7]]
            }
            if key == .save && style == .nextstep { return [0x252525] }
            if key == .save && style == .starship { return [0xc7abff] }
            if hot && style.list { return [0x9efda5] }
            return [c[4], c[5]]
        }
        if style == .aqua {
            return strong ? [0xe0f9ff,0x91caff,0x52aaff,0x88d8ff] : [0xffffff,0xf6f8fb,0xc9d4de,0xffffff]
        }
        if strong {
            if style == .aquagt { return [0x1174ad,0x0061bb,0x004da5,0x0067bd] }
            if style == .bubble2000 { return [0x08798a,0x00485c,0x00657d] }
            if style == .atomicviolet && key == .tab { return [0x2b1b59] }
            return [c[6], c[7]]
        }
        if hot {
            switch style {
            case .atomicviolet: return [0x302054]
            case .afterglow: return [0x512042]
            case .studiorgb: return [0x9efda5]
            case .workbench: return [0xff9e38]
            case .walnut76: return [0x9c4017]
            default: break
            }
        }
        if style == .win31 { return key == .action ? [0xffffff] : [0xeaeaea,0xbcbcbc] }
        if style == .nextstep { return key == .save ? [0x252525] : [0xbbbbbb] }
        if style == .starship && key == .save { return [0xc7abff] }
        if style == .starship && key == .action { return [0x100e18] }
        if key == .save && style == .walnut76 { return [0xe7d8b5,0xd5c39e] }
        if key == .action && style.list { return [0x09100e] }
        if style == .aquagt { return [0xfaffff,0xe1f1fa,0xc3d7e7,0xebfaff] }
        if style == .bubble2000 { return [0xffffff,0xf5fdff,0x9cd0da,0xe9feff] }
        return [c[4],c[5]]
    }

    private var ink: Color {
        if strong { return style.strongInk(key) }
        if key == .save && style == .nextstep { return .white }
        if key == .save && style == .starship { return .black }
        if (hot && style.list) || (!hot && key == .save && style == .walnut76) { return style.hex(0x1e1912) }
        if key == .quit && !hot { return style.danger }
        return style.ink
    }

    private var radius: CGFloat {
        if key == .badge { return 5 }
        switch style {
        case .afterglow: return 10
        case .walnut76: return 5
        case .workbench, .studiorgb: return 2
        case .atomicviolet: return key == .action ? 16 : 40
        case .aquagt: return key == .action ? 16 : 40
        case .bubble2000: return 32
        case .woodgrain: return 6
        case .win31, .win98, .nextstep: return 0
        case .starship: return key == .action ? 7 : 35
        case .aqua: return key == .action ? 12 : 35
        case .platinum: return 5
        }
    }

    func body(content: Content) -> some View {
        let tight: CGFloat = style == .aquagt && key == .action ? 5 : radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: tight,
                                           bottomTrailingRadius: radius, topTrailingRadius: tight)
        let line = style == .atomicviolet ? (scheme == .dark ? Color.yellow : style.accent) : style == .afterglow ? style.danger : ink
        let bevel = style.desktopBevel || style == .workbench || style == .walnut76
        let raised = !flat && !bevel && !style.list && contrast != .increased && !selected && key != .tab
        let quietTab = key == .tab && !selected && !hot
        let colors = paint.map(style.hex)
        content.foregroundStyle(ink)
            .background {
                if !quietTab {
                    shape.fill(LinearGradient(colors: flat || contrast == .increased ? [colors[colors.count / 2]] : colors,
                                              startPoint: .top, endPoint: .bottom))
                        .shadow(color: .white.opacity(raised ? (scheme == .dark ? 0.16 : 0.68) : 0),
                                radius: 2, x: -2, y: -2)
                        .shadow(color: .black.opacity(bevel ? 0.55 : 0.24),
                                radius: raised ? 3 : (bevel ? 0 : 1), x: raised ? 2 : 0, y: raised ? 3 : 1)
                        .overlay {
                            if !flat && (gel || (style == .aqua && !companion)) && contrast != .increased {
                                GeometryReader { proxy in
                                    Capsule().fill(LinearGradient(colors: [.white.opacity(gel ? 0.46 : 0.85), .white.opacity(0.02)],
                                                                  startPoint: .top, endPoint: .bottom))
                                        .frame(height: proxy.size.height * (gel ? 0.29 : 0.38))
                                        .padding(.horizontal, 5).padding(.top, 2)
                                }.clipShape(shape)
                            }
                            if gel && (flat || contrast == .increased) {
                                shape.strokeBorder(ink, lineWidth: 1)
                            } else if gel {
                                shape.strokeBorder(style.accent.opacity(0.68), lineWidth: 1)
                                shape.inset(by: 1).strokeBorder(.white.opacity(0.76), lineWidth: 1)
                            } else if !flat {
                                shape.strokeBorder(LinearGradient(colors: [.white.opacity(bevel || gel ? 0.87 : 0.22),
                                                                            .black.opacity(bevel ? 0.45 : 0.13)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                                   lineWidth: bevel ? 2 : 1)
                            }
                        }
                }
            }
            .overlay {
                if hot || (selected && key != .tab) {
                    shape.strokeBorder(line, lineWidth: contrast == .increased ? 4 : 2).allowsHitTesting(false)
                } else if style.list && key == .action {
                    VStack { Spacer(); style.accent.opacity(0.3).frame(height: 1) }.allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
    }
}

extension View {
    public func consoleKey(_ key: ConsoleKey, style: ConsoleStyle, selected: Bool = false, focused: Bool = false) -> some View {
        modifier(ConsoleFinish(style: style, key: key, selected: selected, cursor: focused))
    }

    @ViewBuilder public func consolePanel(_ style: ConsoleStyle?) -> some View {
        if let style {
            self.foregroundStyle(style.ink).background(ConsoleHousing(style))
                .transformEnvironment(\.suppliedWidgetTheme) { theme in
                    if theme == nil { theme = style.theme }
                }
                .modifier(ConsoleShell(style: style))
        } else { self }
    }
}

public struct ConsoleTile: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.skinKitWidgetTheme) private var widgetTheme
    public let style: ConsoleStyle
    let title: String
    let icon: String
    let value: String?
    let key: ConsoleKey
    let focused: Bool
    let selected: Bool
    let height: CGFloat
    @Environment(\.isFocused) private var focus
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption) private var badgeSize: CGFloat = 11

    public init(_ style: ConsoleStyle, _ title: String, icon: String, value: String? = nil,
                key: ConsoleKey = .action, focused: Bool = false, selected: Bool = false, height: CGFloat = 72) {
        self.style = style
        self.title = title
        self.icon = icon
        self.value = value
        self.key = key
        self.focused = focused
        self.selected = selected
        self.height = height
    }

    public var body: some View {
        let row = style.list && key == .action && !textSize.isAccessibilitySize
        let disc = style == .atomicviolet && key == .action
        let inline = key == .resume || key == .quit
        let layout = row || inline ? AnyLayout(HStackLayout(spacing: inline ? 5 : 10)) : AnyLayout(VStackLayout(spacing: 4))
        let tint = style.group(icon, scheme: scheme)
        let colorful = [.win31, .win98, .platinum, .aqua].contains(style) && key != .tab && !inline
        let glyph = colorful ? tint : style.glyphInk(key, icon: icon, selected: selected, hot: focus || focused, scheme: scheme)
        #if os(iOS)
        let compact = verticalSizeClass == .compact && !textSize.isAccessibilitySize
        #else
        let compact = false
        #endif
        let faceHeight = compact ? min(height, inline || key == .tab ? 44 : 58) : height
        let size = min(max(faceHeight / 72, compact ? 0.91 : 1), 1.65)
        let large = textSize.isAccessibilitySize
        let stacked = large || (value?.count ?? 0) > 3
        return layout {
            HStack(spacing: 4) {
                if selected && key == .tab { Image(systemName: "checkmark").font(.caption.bold()) }
                if !row && !stacked && value?.isEmpty == false { Spacer(minLength: 0) }
                symbol(disc: disc, colorful: colorful, row: row, size: size, glyph: glyph, tint: tint)
                if !row && !stacked, let value, !value.isEmpty {
                    badge(value)
                    Spacer(minLength: 0)
                }
            }
            Text(title).font(widgetTheme.widgetFont(size: max(large ? 20 : 0, labelSize) * size, weight: .semibold, design: style.type))
                .multilineTextAlignment(row ? .leading : .center)
                .lineLimit(large ? nil : 3)
                .minimumScaleFactor(large ? 1 : 0.88)
                .fixedSize(horizontal: false, vertical: true)
            if row {
                Spacer(minLength: 0)
                if let value { Text(value).font(.caption.monospaced()).lineLimit(large ? nil : 2) }
                if focused || focus { Image(systemName: "arrowtriangle.left.fill").font(.caption) }
            } else if stacked, let value, !value.isEmpty {
                badge(value)
            }
        }
        .padding(.horizontal, row ? 12 : style == .starship && key == .action ? 7 : 3)
        .padding(.vertical, compact ? 3 : 6)
        .frame(maxWidth: .infinity, minHeight: row ? max(44, faceHeight * 0.65) : max(44, faceHeight))
        .consoleKey(key, style: style, selected: selected, focused: focused)
        .overlay(alignment: .leading) {
            if style == .starship && key == .action {
                Path { path in
                    path.move(to: CGPoint(x: 4, y: 45))
                    path.addLine(to: CGPoint(x: 4, y: 13))
                    path.addQuadCurve(to: CGPoint(x: 13, y: 4), control: CGPoint(x: 4, y: 4))
                    path.addLine(to: CGPoint(x: 23, y: 4))
                }.stroke(tint, lineWidth: 6).frame(width: 24, height: 46)
                    .frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(value ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func badge(_ value: String) -> some View {
        Text(value).font(.system(size: max(textSize.isAccessibilitySize ? 17 : 0, badgeSize), weight: .bold, design: style.type))
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4).padding(.vertical, 2)
            .consoleKey(.badge, style: style)
    }

    private func symbol(disc: Bool, colorful: Bool, row: Bool, size: CGFloat, glyph: Color, tint: Color) -> some View {
        Image(systemName: icon)
            .resizable().scaledToFit()
            .frame(width: (row ? 17 : 19) * size, height: (row ? 16 : 18) * size)
            .foregroundStyle(glyph)
            .frame(width: (disc ? 34 : colorful ? 27 : 22) * size, height: (disc ? 34 : colorful ? 26 : 22) * size)
            .background {
                if colorful {
                    let radius: CGFloat = style == .aqua ? 12 : style == .platinum ? 5 : 1
                    RoundedRectangle(cornerRadius: radius)
                        .fill(style.hex(style == .platinum ? 0x352c58 : style == .aqua ? 0x07346a : 0x102c51).gradient)
                        .overlay {
                            if style == .aqua {
                                Capsule().fill(.white.opacity(0.24)).frame(height: 7).padding(.horizontal, 4).offset(y: -7)
                            }
                        }
                        .shadow(color: .black.opacity(0.4), radius: style == .aqua ? 1 : 0, x: 0, y: 1)
                } else if disc {
                    Circle().fill(tint.gradient).overlay(Circle().strokeBorder(.white.opacity(0.55)))
                        .shadow(color: .black.opacity(0.85), radius: 1, y: 2)
                }
            }
            .accessibilityHidden(true)
    }
}

extension ConsoleStyle {
    func strongInk(_ key: ConsoleKey) -> Color {
        if key == .tab && self == .atomicviolet { return .white }
        return darkPrimary ? .white : hex(0x161324)
    }

    func glyphInk(_ key: ConsoleKey, icon: String, selected: Bool, hot: Bool, scheme: ColorScheme = .dark) -> Color {
        if key == .resume || (key == .tab && selected) { return strongInk(key) }
        if key == .save && self == .nextstep { return .white }
        if key == .save && self == .starship { return .black }
        if key == .quit && !hot { return danger }
        if (self == .walnut76 && key == .save && !hot) || (hot && list) { return .black }
        if hot && (self == .aquagt || self == .bubble2000) { return .white }
        if key == .action && self == .atomicviolet { return hex(0x211439) }
        if (self == .starship && key == .action) || (self == .afterglow && key != .quit) { return group(icon, scheme: scheme) }
        if self == .workbench && key != .quit { return accent }
        return list ? accent : ink
    }
}

public struct ConsoleStylePicker: View {
    @Binding private var selection: String
    public init(selection: Binding<String>) { _selection = selection }
    public var body: some View {
        Menu {
            Picker("Pause Style", selection: $selection) {
                Text("Classic").tag("classic")
                ForEach(ConsoleStyle.allCases, id: \.rawValue) { style in
                    Text(style.theme.document.name).tag(style.preference)
                }
            }
        } label: {
            Image(systemName: "paintpalette.fill").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Pause Style")
        .accessibilityValue(ConsoleStyle(preference: selection)?.theme.document.name ?? String(localized: "Classic"))
    }
}

extension ConsoleStyle {
    /// Restore a picker selection. Classic and unrecognized preferences use the host layout.
    public init?(preference: String) {
        guard let style = Self.allCases.first(where: { $0.preference == preference }) else { return nil }
        self = style
    }

    public var preference: String {
        switch self {
        case .atomicviolet: "atomicViolet"
        case .studiorgb: "studioRGB"
        case .aquagt: "aquaGT"
        default: rawValue
        }
    }
}
