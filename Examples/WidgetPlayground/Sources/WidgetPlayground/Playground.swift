import AppKit
import SkinKitBezels
import SkinKitWidgets
import SwiftUI

@main
struct PlaygroundApp: App {
    var body: some Scene {
        WindowGroup("SkinKit · Widget Playground") {
            Playground()
                .frame(minWidth: 780, minHeight: 620)
                .onAppear {
                    NSApplication.shared.setActivationPolicy(.regular)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 940, height: 780)
    }
}

enum Preset: String, CaseIterable {
    case afterglow = "Afterglow"
    case workbench = "Workbench"
    case walnut = "Walnut 76"
    case studio = "Studio RGB"
    case violet = "Atomic Violet"
    case racing = "Aqua GT"
    case woodgrain = "Woodgrain"
    case win31 = "Program Manager 3.1"
    case win98 = "Desktop 95/98"
    case starship = "Enterprise Console"
    case aqua = "Aqua Desktop"
    case nextstep = "NeXT Desktop"
    case platinum = "Platinum 8/9"
    case bubble = "Bubble 2000"

    var theme: WidgetTheme {
        switch self {
        case .afterglow: .afterglow
        case .workbench: .workbench
        case .walnut: .walnut76
        case .studio: .studioRGB
        case .violet: .atomicViolet
        case .racing: .aquaGT
        case .woodgrain: .woodgrain
        case .win31: .win31
        case .win98: .win98
        case .starship: .starship
        case .aqua: .aqua
        case .nextstep: .nextstep
        case .platinum: .platinum
        case .bubble: .bubble2000
        }
    }

    var bezel: String {
        switch self {
        case .afterglow, .studio, .walnut, .violet: "studio-monitor"
        case .workbench, .woodgrain, .win31, .win98, .starship, .aqua, .nextstep, .platinum: "computer-monitor"
        case .bubble, .racing: WidgetTheme.bubbleMonitorID
        }
    }
}

/// Static demo art. The screen occupies exactly the aperture reported by the catalog.
private struct Sunset: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 200, y: size.height / 150)
            func block(_ left: CGFloat, _ top: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                context.fill(Path(CGRect(x: left, y: top, width: width, height: height)), with: .color(color))
            }
            let night = Color(red: 0.09, green: 0.05, blue: 0.21)
            let sky = Gradient(colors: [night, .indigo, .pink, .orange])
            context.fill(Path(CGRect(x: 0, y: 0, width: 200, height: 90)),
                         with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 90)))
            for index in 0..<30 {
                block(CGFloat(index * 113 % 200), CGFloat(index * 83 % 48), 1, 1, .white.opacity(0.6))
            }
            for row in -24...24 where row < 0 || !row.isMultiple(of: 4) {
                let radius = sqrt(CGFloat(576 - row * row)).rounded()
                block(100 - radius, CGFloat(61 + row), 2 * radius, 1, .yellow)
            }
            for index in 0..<40 {
                let height = CGFloat(index * 13 % 8 + abs(index - 20) * 2)
                block(CGFloat(index * 5), 90 - height, 5, height, night)
                block(CGFloat(index * 5 + 1), 92 - height, 2, 1, .pink)
            }
            block(0, 90, 200, 60, night)
            for index in 0..<60 {
                let depth = CGFloat(index)
                for sign: CGFloat in [-1, 1] {
                    block(100 + sign * (8 + 1.8 * depth), 90 + depth, 2, 1, .pink)
                    if index % 12 < 6 { block(100 + sign * (3 + depth * 0.68), 90 + depth, 2, 1, .white) }
                }
            }
        }
    }
}

struct Monitor: View {
    let preset: Preset
    let playing: Bool
    let caption: String

    struct Cabinet {
        let image: CGImage
        let tube: CGRect
    }

    // Fixed-size previews. Control changes never re-rasterize the cabinet.
    private static let previews = Preset.allCases.reduce(into: [Preset: Cabinet]()) { result, preset in
        guard let bezel = TVBezelCatalog.bezel(id: preset.bezel),
              let artwork = try? TVBezelArtwork(bezel: bezel),
              let image = artwork.image(pixelWidth: 1056) else { return }
        result[preset] = Cabinet(image: image, tube: artwork.tubeRect)
    }

    var body: some View {
        if let cabinet = Self.previews[preset] {
            Image(decorative: cabinet.image, scale: 1).resizable().scaledToFit()
                .overlay {
                    GeometryReader { proxy in
                        let factor = proxy.size.width / TVBezelArtwork.canvas.width
                        let tube = cabinet.tube
                        ZStack {
                            Sunset()
                            VStack {
                                Text(caption).font(.headline.italic()).lineLimit(1)
                                Spacer()
                                Label(playing ? "PLAYING" : "PAUSED", systemImage: playing ? "play.fill" : "pause.fill")
                                    .font(.system(.caption, design: .monospaced).bold())
                            }.foregroundStyle(.white).padding(12)
                        }
                        .frame(width: tube.width * factor, height: tube.height * factor)
                        .position(x: tube.midX * factor, y: tube.midY * factor)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("\(preset.rawValue) monitor, \(playing ? "playing" : "paused")")
        } else {
            Text("Monitor artwork unavailable")
        }
    }
}

struct Playground: View {
    @State var preset = Preset.bubble
    @State private var showFocus = true
    @State private var playing = false
    @State private var volume = 75.0
    @State private var speed = 1
    @State private var autoSave = true
    @State private var lowPass = false
    @State private var strength = 60.0
    @State private var title = "Beta Racer"
    @State private var saved: Double?
    @State private var overlays: Set<String> = ["Speed"]
    @State private var model = "Autodetect"
    @State private var url = ""
    @State private var status = "Preview only · No emulator connected"
    private let models = ["Autodetect", "Game Boy", "Game Boy Color", "Game Boy Advance"]

    private var validURL: Bool {
        if url.isEmpty { return true }
        guard let value = URL(string: url, encodingInvalidCharacters: false),
              ["http", "https"].contains(value.scheme?.lowercased() ?? "") else { return false }
        return value.host?.isEmpty == false
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("SkinKit").font(.title.bold())
                Spacer()
                Picker("Interface style", selection: $preset) {
                    ForEach(Preset.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.menu).frame(width: 190)
            }
            ScrollView {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 0) {
                        if let style = ConsoleStyle(preset.theme) { ConsoleBelt(style, name: "Provenance") }
                        controls.padding(18)
                    }.frame(maxWidth: .infinity).consolePanel(ConsoleStyle(preset.theme)).clipShape(RoundedRectangle(cornerRadius: 18))
                    VStack(spacing: 0) {
                        if let style = ConsoleStyle(preset.theme) { ConsoleBelt(style, name: "Libretro") }
                        options.padding(18)
                    }.frame(maxWidth: .infinity).consolePanel(ConsoleStyle(preset.theme)).clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding(4)
            }
            HStack {
                Text(status).foregroundStyle(.secondary)
                Spacer()
                Toggle("Show focus on Save", isOn: $showFocus)
            }
        }
        .padding(18)
        .environment(\.skinKitWidgetTheme, preset.theme)
        .tint(preset.theme.color(.accent))
        .preferredColorScheme(ConsoleStyle(preset.theme)?.dark == true ? .dark : .light)
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased()).tracking(1.6)
            .font(.system(.caption, design: .monospaced).bold()).foregroundStyle(preset.theme.color(.accent))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("01 / Pause menu")
            Monitor(preset: preset, playing: playing, caption: title)
            HStack {
                Button {
                    saved = volume
                    status = "Saved volume at \(Int(volume))%"
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.skinKit(.actionTile, isFocused: showFocus))
                Button {
                    if let saved { volume = saved }
                    status = "Saved volume restored"
                } label: {
                    Label("Load", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.skinKit(.actionTile)).disabled(saved == nil)
            }
            heading("Game speed")
            HStack {
                ForEach([1, 2, 3, 4], id: \.self) { value in
                    Button { speed = value } label: {
                        HStack(spacing: 4) {
                            if speed == value { Image(systemName: "checkmark").accessibilityHidden(true) }
                            Text("\(value)×").bold()
                        }.frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.skinKit(.tab, selected: speed == value))
                }
            }
            level("Volume", value: $volume, range: 0...100)
            Toggle("Save on quit", isOn: $autoSave).toggleStyle(.skinKit)
            HStack {
                Button {
                    volume = 75
                    speed = 1
                    autoSave = true
                    saved = nil
                    status = "Playback controls reset"
                } label: {
                    Text("Reset").frame(width: 88, height: 46)
                }.buttonStyle(.skinKit(.destructiveButton))
                Button { playing.toggle() } label: {
                    Label(playing ? "Pause" : "Resume", systemImage: playing ? "pause.fill" : "play.fill")
                        .bold().frame(maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.skinKit(.primaryButton))
            }
        }
    }

    private func level(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack {
            HStack {
                Text(label).bold()
                Spacer()
                Text("\(Int(value.wrappedValue))%").monospacedDigit().padding(.horizontal, 10)
                    .frame(height: 26).skinKitSurface(.badge)
            }
            Slider(value: value, in: range, step: 5) { Text(label) }.labelsHidden()
                .padding(.horizontal, 12).frame(minHeight: 40).skinKitSurface(.secondaryButton)
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("02 / mGBA sample")
            Picker("Game Boy model", selection: $model) {
                ForEach(models, id: \.self) { Text($0) }
            }.pickerStyle(.radioGroup).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .skinKitSurface(.actionTile)
            Toggle("Low-pass filter", isOn: $lowPass).toggleStyle(.skinKit)
            level("Filter strength", value: $strength, range: 5...95).disabled(!lowPass)
            heading("03 / Frontend controls")
            HStack {
                ForEach(["Speed", "Battery", "Clock"], id: \.self) { item in
                    Button {
                        if !overlays.insert(item).inserted { overlays.remove(item) }
                    } label: {
                        Label(item, systemImage: overlays.contains(item) ? "checkmark.square.fill" : "square")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.skinKit(.secondaryButton, selected: overlays.contains(item)))
                }
            }
            field("Display name", value: $title)
            field("Preset URL", value: $url)
            Text(validURL ? "Optional · No network requests" : "Use a full HTTP or HTTPS address.")
                .foregroundStyle(preset.theme.color(validURL ? .text : .destructive))
            Button {
                model = models[0]
                lowPass = false
                strength = 60
                status = "Core sample defaults restored"
            } label: {
                Text("Restore core defaults").frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.skinKit(.secondaryButton))
        }
    }

    private func field(_ label: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).bold()
            TextField(label, text: value).textFieldStyle(.plain).padding(.horizontal, 16)
                .frame(minHeight: 44).skinKitSurface(.secondaryButton)
        }
    }
}
