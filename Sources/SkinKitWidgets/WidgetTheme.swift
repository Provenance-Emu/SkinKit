import Foundation
import SkinKit2Core
import SkinKitWidgetCore
import SwiftUI

/// A document and independently replaceable sRGB colors, scoped to a view tree.
public struct WidgetTheme: Sendable, Equatable {
    public let document: WidgetStyleDocument
    public let palette: [WidgetToken: Skin2Color]

    public init(document: WidgetStyleDocument, palette: [WidgetToken: Skin2Color]) {
        self.document = document
        self.palette = palette
    }

    private static let fallback: [WidgetToken: Skin2Color] = [
        .surface: .rgb(0x221934), .text: .rgb(0xfff5ff), .selection: .rgb(0x542445),
        .accent: .rgb(0x63e6f5), .focus: .rgb(0xff80bd), .primary: .rgb(0x67e8fa),
        .onPrimary: .rgb(0x111229), .destructive: .rgb(0xff9cb7), .muted: .rgb(0xc1b7d1)
    ]

    func color(_ value: WidgetColor) -> Skin2Color {
        switch value {
        case .token(let token): return palette[token] ?? Self.fallback[token] ?? .rgb(0)
        case .hex(let value): return Skin2Color(hex: value) ?? .rgb(0)
        }
    }

    public func color(_ token: WidgetToken) -> Color { color(.token(token)).swiftUI }

    public static let afterglow = WidgetTheme(
        document: reference(.afterglow), palette: fallback
    )
    public static let workbench = WidgetTheme(document: reference(.workbench), palette: [
        .surface: .rgb(0xeeeade), .text: .rgb(0x202128), .selection: .rgb(0xffab4b),
        .accent: .rgb(0x1246aa), .focus: .rgb(0x13398c), .primary: .rgb(0x1549b9),
        .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x962715), .muted: .rgb(0x59554e)
    ])
    public static let bubble2000 = WidgetTheme(document: reference(.bubble), palette: [
        .surface: .rgb(0xe6f7fa), .text: .rgb(0x102d42), .selection: .rgb(0x53ced7),
        .accent: .rgb(0x006072), .focus: .rgb(0x003c63), .primary: .rgb(0x006072),
        .onPrimary: .rgb(0xffffff), .destructive: .rgb(0x932045), .muted: .rgb(0x476271)
    ])

    public static let bubbleMonitorID = "org.provenance.bubble2000.monitor"

    private enum Family: String {
        case afterglow, workbench, bubble = "bubble2000"
    }

    private static func reference(_ family: Family) -> WidgetStyleDocument {
        let name: String
        let face: WidgetFace
        let finish: WidgetProperty
        switch family {
        case .afterglow:
            name = "Afterglow"
            face = .roundedRect(radius: 10)
            finish = .material(.crt, intensity: 0.32)
        case .workbench:
            name = "Workbench"
            face = .rectangle
            finish = .material(.plasticGrain, intensity: 0.75)
        case .bubble:
            name = "Bubble 2000"
            face = .capsule
            finish = .material(.gloss, intensity: 0.8)
        }
        func key(_ role: WidgetRole) -> WidgetDefinition {
            Widget(role) {
                Face(role == .actionTile && family == .bubble ? .roundedRect(radius: 20) : face)
                finish
                Ring(.token(family == .afterglow ? .accent : .text), width: 1)
                When(.focused) { Ring(.token(.focus), width: 3) }
                When(.pressed) { OffsetY(family == .workbench ? 2 : 1) }
                When(.disabled) { Fill(.token(.surface)) }
            }
        }
        do {
            let appearance = try ConsoleStyle(rawValue: family.rawValue)?.appearance()
            return try WidgetStyleDocument(format: .widgets2, id: "org.provenance." + family.rawValue,
                                           name: name, appearance: appearance) {
                Widget(.panel) {
                    Face(.roundedRect(radius: family == .workbench ? 2 : family == .bubble ? 26 : 14))
                    Fill(.token(.surface))
                    Ring(.token(family == .bubble ? .selection : .accent), width: 2)
                    WidgetProperty.material(family == .bubble ? .brushedMetal : .plasticGrain, intensity: 0.35)
                }
                key(.primaryButton)
                key(.secondaryButton)
                key(.actionTile)
                key(.destructiveButton)
                key(.tab)
                key(.badge)
            }
        } catch {
            preconditionFailure("Invalid built-in widget style \(name): \(error)")
        }
    }
}

extension Skin2Color {
    static func rgb(_ value: Int) -> Self {
        Self(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    var swiftUI: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: Self) -> Double {
        (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
    }

    /// When even the higher-contrast black or white ink misses the target, shift only
    /// the backing toward the opposite endpoint. Stop at the first sufficient step.
    func adjustedBacking(for ink: Self, minimum: Double) -> Self {
        let endpoint = ink.red == 0 ? 1.0 : 0.0
        for step in 1...16 {
            let amount = Double(step) / 16
            func mix(_ value: Double) -> Double { value * (1 - amount) + endpoint * amount }
            let candidate = Self(red: mix(red), green: mix(green), blue: mix(blue))
            if candidate.contrast(with: ink) >= minimum { return candidate }
        }
        return Self(red: endpoint, green: endpoint, blue: endpoint)
    }

    func readable(on background: Self, minimum: Double) -> Self {
        if alpha == 1, contrast(with: background) >= minimum { return self }
        return .rgb(background.luminance > 0.179 ? 0 : 0xffffff)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: WidgetTheme? = nil
}

extension EnvironmentValues {
    var suppliedWidgetTheme: WidgetTheme? {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }

    public var skinKitWidgetTheme: WidgetTheme {
        get { suppliedWidgetTheme ?? .afterglow }
        set { self[ThemeKey.self] = newValue }
    }
}
