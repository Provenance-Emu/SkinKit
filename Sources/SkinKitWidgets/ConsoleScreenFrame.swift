import SwiftUI

struct ConsoleRim: View {
    let style: ConsoleStyle
    let radius: CGFloat
    var body: some View {
        let edge = RoundedRectangle(cornerRadius: style.desktopBevel || style == .workbench ? 2 : radius, style: .continuous)
        ZStack {
            edge.strokeBorder(style.accent.opacity(0.68), lineWidth: 1)
            edge.inset(by: 1).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.86), .white.opacity(0.24), .black.opacity(0.27)],
                               startPoint: .top, endPoint: .bottom), lineWidth: 2)
            edge.inset(by: 3).strokeBorder(style.ink.opacity(0.18))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct ConsoleScreenFrame: ViewModifier {
    let name: String
    let hasToolbar: Bool
    @Environment(\.appConsoleStyle) private var style

    func body(content: Content) -> some View {
        // Scope changes must leave the destination (and its navigation state) in the same slot.
        let active = style != nil
        let radius: CGFloat = style.map { $0.desktopBevel || $0 == .workbench ? 2 : 22 } ?? 0
        let inset: CGFloat = active ? 4 : 0
        let innerRadius = max(0, radius - inset)
        return VStack(spacing: 0) {
            if let style, !(hasToolbar && style.usesWindowToolbar) {
                ConsoleBelt(style, name: name)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: innerRadius, topTrailingRadius: innerRadius))
            }
            content.frame(maxWidth: active ? .infinity : nil, maxHeight: active ? .infinity : nil)
        }
        .padding(inset)
        // Clip the chrome alone. Even a zero-radius clip on the stack cuts off
        // the host's shadows, overlays and focus effects when widgets are off.
        .background {
            if let style {
                ConsoleHousing(style)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if let style { ConsoleRim(style: style, radius: 22) }
        }
        .padding(.horizontal, active ? 5 : 0)
        .padding(.vertical, active ? 3 : 0)
    }
}

private struct ConsoleSectionLabel: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            HStack(spacing: 9) {
                content.font(.system(.caption, design: style.type, weight: .heavy))
                    .textCase(.uppercase).tracking(1.35).foregroundStyle(style.ink)
                    .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                Rectangle().fill(style.ink.opacity(0.26)).frame(height: 1)
                    .shadow(color: .white.opacity(0.65), radius: 0, y: 1)
                    .accessibilityHidden(true)
            }.padding(.vertical, 4).accessibilityAddTraits(.isHeader)
        } else { content }
    }
}

private struct ConsoleTool: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            content.font(.subheadline.weight(.semibold))
                .padding(.horizontal, 8).frame(minWidth: 32, minHeight: 30)
                .consoleKey(.secondary, style: style)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        } else { content }
    }
}

struct ConsoleLibraryFace: ViewModifier {
    let style: ConsoleStyle
    let focused: Bool
    func body(content: Content) -> some View {
        content.padding(5).foregroundStyle(style.ink)
            .consoleKey(.action, style: style, focused: focused)
            .overlay { ConsoleRim(style: style, radius: 16) }
            .shadow(color: .black.opacity(0.17), radius: 2, y: 2)
    }
}

extension View {
    public func consoleScreen(_ name: String, hasToolbar: Bool = false) -> some View {
        modifier(ConsoleScreenFrame(name: name, hasToolbar: hasToolbar))
    }
    public func consoleSectionLabel() -> some View { modifier(ConsoleSectionLabel()) }
    public func consoleToolLabel() -> some View { modifier(ConsoleTool()) }
}

#if os(iOS)
private struct ConsoleSearch: ViewModifier {
    @Environment(\.appConsoleStyle) private var style
    @Binding var text: String
    let prompt: String
    @State private var nativeSearchPresented = false
    @FocusState private var customFieldFocused: Bool
    @State private var editingStyle: ConsoleStyle?

    // Finish editing with the existing field, even if another window changes the scope.
    private var fieldStyle: ConsoleStyle? {
        if nativeSearchPresented { return nil }
        return customFieldFocused ? (editingStyle ?? style) : style
    }

    func body(content: Content) -> some View {
        // Keep the results in one slot. Only the search control changes when the user
        // switches scope in Settings. Native search is presented by the enclosing navigation bar.
        VStack(spacing: 0) {
            if let style = fieldStyle {
                ConsoleSearchField(style, text: $text) {
                    TextField(prompt, text: $text).autocorrectionDisabled()
                        .textInputAutocapitalization(.never).submitLabel(.search)
                        .focused($customFieldFocused)
                        .onChange(of: customFieldFocused) { _, focused in
                            editingStyle = focused ? style : nil
                        }
                }.padding(8)
            } else {
                Color.clear.frame(height: 0)
                    .searchable(text: $text, isPresented: $nativeSearchPresented, prompt: prompt)
            }
            content
        }
    }
}
extension View {
    public func consoleSearchable(text: Binding<String>, prompt: String) -> some View {
        modifier(ConsoleSearch(text: text, prompt: prompt))
    }
}
#endif

extension View {
    /// Custom keys supply their own material. Keep the availability check in ViewBuilder:
    /// putting it in ToolbarContentBuilder emits an unavailable descriptor in arm64 archives.
    @ViewBuilder
    public func consoleToolbar<Items: ToolbarContent>(_ style: ConsoleStyle?,
                                                      @ToolbarContentBuilder items: () -> Items) -> some View {
        #if os(iOS) && compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.toolbar { items().sharedBackgroundVisibility(style == nil ? .automatic : .hidden) }
        } else {
            self.toolbar(content: items)
        }
        #else
        self.toolbar(content: items)
        #endif
    }
}
