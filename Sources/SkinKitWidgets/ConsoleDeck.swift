import SwiftUI

/// Native controls use the same artwork whether hosted in a grid, a rail or a list.
public enum ConsoleStyle: String, CaseIterable, Sendable {
    case afterglow, walnut76, workbench, studiorgb, atomicviolet, aquagt, bubble2000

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
        }
    }

    public var dark: Bool { [.afterglow, .walnut76, .studiorgb, .atomicviolet].contains(self) }
    public var ink: Color { hex(colors[0]) }
    public var accent: Color { hex(colors[1]) }
    public var danger: Color { hex(colors[8]) }
    public var list: Bool { self == .studiorgb }
    public var type: Font.Design {
        switch self {
        case .studiorgb, .workbench: .monospaced
        case .atomicviolet, .bubble2000: .rounded
        default: .default
        }
    }

    // Ink, accent, housing pair, key pair, primary pair and destructive ink.
    fileprivate var colors: [Int] {
        switch self {
        case .afterglow: [0xfff2ff,0x6deafa,0x271733,0x110d26,0x302044,0x1e1833,0x61eaf4,0x95baff,0xff90ba]
        case .walnut76: [0xfff1cd,0xffb45d,0x38342c,0x201f1b,0x49473d,0x33312c,0xffab54,0xec752b,0xffa482]
        case .workbench: [0x23201d,0x1646ad,0xd4cfbf,0xd4cfbf,0xebe8dc,0xf6f3e9,0x164bc0,0x1039a5,0x9c300b]
        case .studiorgb: [0xe5f4eb,0x8bfd95,0x12181a,0x101716,0x2d3335,0x252c2d,0x9efda5,0x90fca1,0xffa793]
        case .atomicviolet: [0xfff7ff,0xffebb6,0x7051aa,0x412977,0x503582,0x32205c,0xffea85,0xffb844,0xffd0e7]
        case .aquagt: [0x092b4f,0x005a99,0xe0f2ff,0xaec9df,0xfaffff,0xc3d7e7,0x61cfff,0x0061bb,0x9e2254]
        case .bubble2000: [0x102e41,0x00566c,0xeffafa,0xc4e4e9,0xffffff,0x91ced9,0x0089a4,0x00485c,0x90233d]
        }
    }

    fileprivate func hex(_ value: Int) -> Color {
        Color(.sRGB, red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    fileprivate func group(_ icon: String) -> Color {
        let groups = [(["clock","forward","speed","timer"],0x67e8fa),(["camera","photo","square.grid","stack"],0xffce62),
                      (["gamecontroller","dpad","info","network","gear"],0x9ebaff),(["arrow.down","memory","save"],0x70f1bc),
                      (["record","power","xmark"],0xff808e),(["arrow.clockwise","counterclockwise"],0xff90bb)]
        return hex(groups.first { group in group.0.contains { icon.contains($0) } }?.1 ?? 0xc3a4ff)
    }
}

public enum ConsoleKey: Sendable { case action, save, tab, resume, quit, secondary, badge }

public struct ConsoleHousing: View {
    let style: ConsoleStyle
    public init(_ style: ConsoleStyle) { self.style = style }

    public var body: some View {
        let colors = style.colors
        LinearGradient(colors: [style.hex(colors[2]), style.hex(colors[3])], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    if style == .atomicviolet || style == .aquagt {
                        let violet = style == .atomicviolet
                        for y in stride(from: violet ? -size.width : 0, to: size.height, by: violet ? 24 : 3) {
                            var line = Path()
                            line.move(to: CGPoint(x: 0, y: y))
                            line.addLine(to: CGPoint(x: size.width, y: y + (violet ? size.width : 0)))
                            context.stroke(line, with: .color(.white.opacity(violet ? 0.055 : 0.23)), lineWidth: 1)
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

public struct ConsoleBelt: View {
    private let style: ConsoleStyle
    private let name: String
    public init(_ style: ConsoleStyle, name: String) { self.style = style; self.name = name }

    private var stripe: some View {
        Canvas { context, size in
            let color = style == .workbench || style == .aquagt ? Color.white : style == .afterglow ? style.danger : style.ink
            if style == .studiorgb {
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
        let pair: [Int] = switch style {
        case .walnut76: [0xf4e5be,0xa68d5b]
        case .workbench: [0x164bc0,0x164bc0]
        case .aquagt: [0x092b4f,0x0077a9]
        case .bubble2000: [0xefffff,0x70bfca]
        default: []
        }
        HStack {
            stripe
            Spacer(minLength: 2)
            Text("Ⅱ " + name.uppercased()).font(.system(size: 11, weight: .black, design: style.type))
                .italic().tracking(1.6).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            Spacer(minLength: 2)
            stripe
        }
        .foregroundStyle(style == .walnut76 ? Color.black : style == .afterglow ? style.danger : style.dark || style == .workbench || style == .aquagt ? .white : style.ink)
        .padding(.horizontal, 14).frame(height: 26)
        .background { if !pair.isEmpty { LinearGradient(colors: pair.map(style.hex), startPoint: .top, endPoint: .bottom) } }
        .accessibilityHidden(true)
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
    private var hot: Bool { focus || cursor }
    private var gel: Bool { style == .bubble2000 || style == .aquagt }
    private var strong: Bool { key == .resume || (key == .tab && selected) || (hot && gel) }

    private var paint: [Int] {
        let c = style.colors
        if strong {
            if style == .aquagt { return [0x288bc8,0x0061bb,0x004da5,0x0067bd] }
            if style == .bubble2000 { return [0x138497,0x00485c,0x00657d] }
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
        if key == .save && style == .walnut76 { return [0xe7d8b5,0xd5c39e] }
        if key == .action && style.list { return [0x09100e] }
        if style == .aquagt { return [0xfaffff,0xe1f1fa,0xc3d7e7,0xebfaff] }
        if style == .bubble2000 { return [0xffffff,0xf5fdff,0x9cd0da,0xe9feff] }
        return [c[4],c[5]]
    }

    private var ink: Color {
        if strong { return style.strongInk(key) }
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
        }
    }

    func body(content: Content) -> some View {
        let tight: CGFloat = style == .aquagt && key == .action ? 5 : radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: tight,
                                           bottomTrailingRadius: radius, topTrailingRadius: tight)
        let line = style == .atomicviolet ? Color.yellow : style == .afterglow ? style.danger : style == .workbench || style.list ? Color.black : style.ink
        let bevel = style == .workbench || style == .walnut76
        let quietTab = key == .tab && !selected && !hot
        let colors = paint.map(style.hex)
        content.foregroundStyle(ink)
            .background {
                if !quietTab {
                    shape.fill(LinearGradient(colors: flat || contrast == .increased ? [colors[colors.count / 2]] : colors,
                                              startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(bevel ? 0.55 : 0.22), radius: bevel ? 0 : 1, y: bevel ? 2 : 1)
                        .overlay {
                            if !flat {
                                shape.strokeBorder(LinearGradient(colors: [.white.opacity(bevel || gel ? 0.87 : 0.22),
                                                                            .black.opacity(bevel ? 0.45 : 0.13)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                                   lineWidth: bevel ? 2 : 1)
                            }
                        }
                }
            }
            .overlay {
                if hot || selected && key != .tab {
                    shape.strokeBorder(line, lineWidth: contrast == .increased ? 4 : 2)
                } else if style.list && key == .action {
                    VStack { Spacer(); style.accent.opacity(0.3).frame(height: 1) }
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
                .environment(\.colorScheme, style.dark ? .dark : .light)
        } else { self }
    }
}

public struct ConsoleTile: View {
    public let style: ConsoleStyle
    let title: String
    let icon: String
    let value: String?
    let key: ConsoleKey
    let focused: Bool
    let selected: Bool
    let height: CGFloat
    @Environment(\.isFocused) private var focus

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
        let row = style.list && key == .action
        let disc = style == .atomicviolet && key == .action
        let inline = key == .resume || key == .quit
        let layout = row || inline ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 4))
        let tint = style.group(icon)
        let glyph = style.glyphInk(key, icon: icon, selected: selected, hot: focus || focused)
        let size = min(height / 72, 1.65)
        return layout {
            Image(systemName: icon)
                .font(.system(size: (row ? 16 : 18) * size, weight: .medium))
                .foregroundStyle(glyph)
                .frame(width: (disc ? 34 : 23) * size, height: (disc ? 34 : 22) * size)
                .background {
                    if disc {
                        Circle().fill(tint.gradient).overlay(Circle().strokeBorder(.white.opacity(0.55)))
                            .shadow(color: .black.opacity(0.85), radius: 1, y: 2)
                    }
                }
                .accessibilityHidden(true)
            Text(title).font(.system(size: 13 * size, weight: .semibold, design: style.type))
                .multilineTextAlignment(row ? .leading : .center).lineLimit(2).minimumScaleFactor(0.76)
            if row {
                Spacer(minLength: 0)
                if let value { Text(value).font(.caption.monospaced()).lineLimit(1) }
                if focused || focus { Image(systemName: "arrowtriangle.left.fill").font(.caption) }
            }
        }
        .padding(.horizontal, row ? 12 : 4)
        .frame(maxWidth: .infinity, minHeight: row ? max(46, height * 0.65) : height)
        .consoleKey(key, style: style, selected: selected, focused: focused)
        .overlay(alignment: .topTrailing) {
            if let value, !row, !value.isEmpty {
                Text(value).font(.system(size: 10 * size, weight: .bold, design: style.type))
                    .lineLimit(1).minimumScaleFactor(0.7).padding(3)
                    .consoleKey(.badge, style: style).padding(4)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(value ?? "")
    }
}

extension ConsoleStyle {
    func strongInk(_ key: ConsoleKey) -> Color {
        if key == .tab && self == .atomicviolet { return .white }
        return self == .workbench || self == .aquagt || self == .bubble2000 ? .white : hex(0x161324)
    }

    func glyphInk(_ key: ConsoleKey, icon: String, selected: Bool, hot: Bool) -> Color {
        if key == .resume || (key == .tab && selected) { return strongInk(key) }
        if key == .action && self == .atomicviolet { return hex(0x211439) }
        if key != .quit && self == .afterglow { return group(icon) }
        if key != .quit && self == .workbench { return accent }
        if key == .quit && !hot { return danger }
        if self == .walnut76 && key == .save && !hot || hot && list { return .black }
        if hot && (self == .aquagt || self == .bubble2000) { return .white }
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
        }.accessibilityLabel("Pause Style")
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
