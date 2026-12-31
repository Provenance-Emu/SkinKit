import SwiftUI

/// A noninteractive viewport. The host supplies a completed frame, never a live drawable.
public struct ConsoleWindow: View {
    private let style: ConsoleStyle
    private let image: Image
    private let description: String?
    @Environment(\.accessibilityReduceTransparency) private var flat
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ style: ConsoleStyle, image: Image, accessibilityLabel: String? = nil) {
        self.style = style
        self.image = image
        self.description = accessibilityLabel
    }

    private var radius: CGFloat {
        switch style {
        case .walnut76, .woodgrain: 44
        case .bubble2000: 28
        case .aquagt, .aqua: 21
        case .atomicviolet, .studiorgb, .starship: 12
        default: 2
        }
    }

    private var rim: Color {
        switch style {
        case .walnut76, .woodgrain: Color(red: 0.82, green: 0.68, blue: 0.42)
        case .bubble2000: Color(red: 0.33, green: 0.81, blue: 0.86)
        case .atomicviolet: Color(red: 0.58, green: 0.46, blue: 0.81)
        case .aquagt, .aqua: Color(red: 0.66, green: 0.76, blue: 0.86)
        case .afterglow, .starship: style.accent
        default: style.ink
        }
    }

    public var body: some View {
        let bubble = style == .bubble2000
        let lip: CGFloat = bubble ? 13 : style == .afterglow ? 1 : 6
        let shell = RoundedRectangle(cornerRadius: radius + lip, style: .continuous)
        let glass = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let simple = flat || contrast == .increased
        Color.black
            .overlay { image.resizable().interpolation(.high).scaledToFit() }
            .clipShape(glass)
            .overlay { glass.strokeBorder(.black.opacity(0.75), lineWidth: 3) }
            .padding(2)
            .background(.black, in: glass)
            .overlay { glass.strokeBorder(rim, lineWidth: 1) }
            .padding(lip)
            .background {
                if simple {
                    shell.fill(rim)
                } else if bubble {
                    shell.fill(LinearGradient(colors: [.white, rim, .white, rim, .cyan.opacity(0.6)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay { ribs.clipShape(shell) }
                } else {
                    ConsoleHousing(style).clipShape(shell)
                }
            }
            .overlay {
                shell.strokeBorder(rim, lineWidth: 1)
                if bubble && !simple {
                    shell.inset(by: 1).strokeBorder(.white.opacity(0.8), lineWidth: 1)
                    HStack {
                        screw
                        Spacer()
                        screw
                    }.padding(10).frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .frame(idealHeight: 144)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(description ?? ""))
            .accessibilityAddTraits(.isImage)
            .accessibilityHidden(description == nil)
    }

    private var ribs: some View {
        Canvas { context, size in
            for x in stride(from: CGFloat.zero, to: size.width, by: 5) {
                context.fill(Path(CGRect(x: x, y: 0, width: 2, height: size.height)), with: .color(.white.opacity(0.32)))
                context.fill(Path(CGRect(x: x + 2, y: 0, width: 1, height: size.height)), with: .color(.black.opacity(0.13)))
            }
        }
    }

    private var screw: some View {
        Circle().fill(LinearGradient(colors: [.white, .gray, .white], startPoint: .top, endPoint: .bottom))
            .overlay { Circle().strokeBorder(.black.opacity(0.45)) }
            .overlay { Capsule().fill(.black.opacity(0.6)).frame(width: 7, height: 1.5).rotationEffect(.degrees(45)) }
            .frame(width: 11, height: 11)
    }
}

struct ConsoleShell: ViewModifier {
    let style: ConsoleStyle
    func body(content: Content) -> some View {
        if style == .bubble2000 {
            let edge = RoundedRectangle(cornerRadius: 29, style: .continuous)
            content.clipShape(edge)
                .overlay {
                    ZStack {
                        edge.strokeBorder(.cyan.opacity(0.7), lineWidth: 3)
                        edge.inset(by: 2).strokeBorder(.white, lineWidth: 1)
                        edge.inset(by: 6).strokeBorder(style.accent.opacity(0.65), lineWidth: 1)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
        } else if style == .aqua {
            // The title bar and the housing share a single continuous contour.
            let edge = RoundedRectangle(cornerRadius: 18, style: .continuous)
            content.clipShape(edge)
                .overlay { edge.strokeBorder(.black.opacity(0.26)).allowsHitTesting(false) }
        } else {
            content
        }
    }
}
