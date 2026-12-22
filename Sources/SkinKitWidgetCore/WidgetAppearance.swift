import Foundation

/// System families preserve Dynamic Type and avoid fetching assets during gameplay.
public enum WidgetFontDesign: String, Codable, Sendable {
    case system, rounded, serif, monospaced
}

/// Sparse token overrides. A missing token inherits the host palette.
public struct WidgetPalette: Codable, Equatable, Sendable {
    public let colors: [WidgetToken: String]

    public init(_ colors: [WidgetToken: String]) throws {
        for (token, color) in colors {
            try WidgetColor.hex(color).validate(token.rawValue)
        }
        self.colors = colors
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.widgetFields(WidgetToken.allCases.map(\.rawValue))
        var colors = [WidgetToken: String]()
        for token in WidgetToken.allCases where fields.contains(Field(token.rawValue)) {
            colors[token] = try fields.read(String.self, token.rawValue)
        }
        try self.init(colors)
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        for (token, color) in colors { try fields.put(color, token.rawValue) }
    }
}

public struct WidgetAppearance: Codable, Equatable, Sendable {
    public let light: WidgetPalette?
    public let dark: WidgetPalette?
    public let font: WidgetFontDesign?

    public init(light: WidgetPalette? = nil, dark: WidgetPalette? = nil, font: WidgetFontDesign? = nil) {
        self.light = light
        self.dark = dark
        self.font = font
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.widgetFields(["light", "dark", "font"])
        light = fields.contains(Field("light")) ? try fields.read(WidgetPalette.self, "light") : nil
        dark = fields.contains(Field("dark")) ? try fields.read(WidgetPalette.self, "dark") : nil
        font = fields.contains(Field("font")) ? try fields.read(WidgetFontDesign.self, "font") : nil
    }
}
