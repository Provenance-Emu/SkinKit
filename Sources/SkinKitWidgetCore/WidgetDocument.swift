import Foundation
import SkinKit2Core

struct Field: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ key: String) { stringValue = key }
    init(stringValue: String) { self.init(stringValue) }
    init?(intValue: Int) { nil }
}

extension Decoder {
    func widgetFields(_ allowed: [String]) throws -> KeyedDecodingContainer<Field> {
        let fields = try container(keyedBy: Field.self)
        for key in fields.allKeys where !allowed.contains(key.stringValue) {
            throw WidgetStyleError.invalid((codingPath + [key]).map(\.stringValue).joined(separator: "."))
        }
        return fields
    }
}

extension KeyedDecodingContainer where Key == Field {
    func read<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try decode(type, forKey: Field(name))
    }
}

extension KeyedEncodingContainer where Key == Field {
    mutating func put<T: Encodable>(_ value: T, _ name: String) throws {
        try encode(value, forKey: Field(name))
    }
}

extension WidgetRecipe: Codable {
    private static let keys = ["face", "fill", "ink", "material", "ring", "offsetY"]

    private static func properties(_ fields: KeyedDecodingContainer<Field>) throws -> [WidgetProperty] {
        try fields.allKeys.filter { $0.stringValue != "states" }.map { key in
            switch key.stringValue {
            case "face": return .face(try fields.decode(WidgetFace.self, forKey: key))
            case "fill": return .fill(try fields.decode(WidgetColor.self, forKey: key))
            case "ink": return .ink(try fields.decode(WidgetColor.self, forKey: key))
            case "material":
                let material = try fields.superDecoder(forKey: key).widgetFields(["name", "intensity"])
                return .material(try material.read(Skin2MaterialName.self, "name"),
                                 intensity: try material.read(Double.self, "intensity"))
            case "ring":
                let ring = try fields.superDecoder(forKey: key).widgetFields(["color", "width"])
                return .ring(try ring.read(WidgetColor.self, "color"), width: try ring.read(Double.self, "width"))
            default: return .offsetY(try fields.decode(Double.self, forKey: key))
            }
        }
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.widgetFields(Self.keys + ["states"])
        var entries = try Self.properties(fields).map(WidgetEntry.property)
        let key = Field("states")
        if fields.contains(key) {
            let patches = try fields.superDecoder(forKey: key).widgetFields(WidgetState.allCases.map(\.rawValue))
            for state in WidgetState.allCases where patches.contains(Field(state.rawValue)) {
                let patch = try patches.superDecoder(forKey: Field(state.rawValue)).widgetFields(Self.keys)
                entries.append(.when(state, try Self.properties(patch)))
            }
        }
        try self.init(entries, path: decoder.codingPath.map(\.stringValue).joined(separator: "."))
    }

    private func write(_ values: [String: WidgetProperty], to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        for (key, property) in values {
            switch property {
            case .face(let face): try fields.put(face, key)
            case .fill(let color), .ink(let color): try fields.put(color, key)
            case .offsetY(let value): try fields.put(value, key)
            case .material(let name, let intensity):
                var material = fields.nestedContainer(keyedBy: Field.self, forKey: Field(key))
                try material.put(name, "name")
                try material.put(intensity, "intensity")
            case .ring(let color, let width):
                var ring = fields.nestedContainer(keyedBy: Field.self, forKey: Field(key))
                try ring.put(color, "color")
                try ring.put(width, "width")
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        try write(properties, to: encoder)
        if !states.isEmpty {
            var fields = encoder.container(keyedBy: Field.self)
            var patches = fields.nestedContainer(keyedBy: Field.self, forKey: Field("states"))
            for (state, patch) in states {
                try write(patch, to: patches.superEncoder(forKey: Field(state.rawValue)))
            }
        }
    }
}

/// Authored values only. Use importJSON for external bytes before a decoder can discard duplicate keys.
public struct WidgetStyleDocument: Codable, Equatable, Sendable {
    public enum Format: String, Codable, Sendable { case widgets1 = "skinkit.widgets/1", widgets2 = "skinkit.widgets/2", widgets3 = "skinkit.widgets/3" }
    public enum Base: String, Codable, Sendable { case standard1 = "standard/1" }

    public let id: String
    public let name: String
    public let widgets: [WidgetRole: WidgetRecipe]
    public let appearance: WidgetAppearance?
    public var format: Format { Self.format(for: appearance) }

    private static func format(for appearance: WidgetAppearance?) -> Format {
        guard let appearance else { return .widgets1 }
        return appearance.fontName == nil ? .widgets2 : .widgets3
    }
    public var base: Base { .standard1 }

    public init(format: Format = .widgets1, id: String, name: String, base: Base = .standard1,
                appearance: WidgetAppearance? = nil, @WidgetBuilder _ content: () -> [WidgetDefinition]) throws {
        var widgets = [WidgetRole: WidgetRecipe]()
        for definition in content() {
            let path = "widgets." + definition.role.rawValue
            guard widgets[definition.role] == nil else { throw WidgetStyleError.duplicate(path) }
            widgets[definition.role] = try WidgetRecipe(definition.entries, path: path)
        }
        guard format == Self.format(for: appearance) else { throw WidgetStyleError.invalid("appearance") }
        try self.init(id: id, name: name, widgets: widgets, appearance: appearance)
    }

    private init(id: String, name: String, widgets: [WidgetRole: WidgetRecipe], appearance: WidgetAppearance?) throws {
        self.appearance = appearance
        guard id.utf8.count <= 128,
              id.range(of: #"\A[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+\z"#, options: .regularExpression) != nil else {
            throw WidgetStyleError.invalid("id")
        }
        guard (1...64).contains(name.unicodeScalars.count) else { throw WidgetStyleError.invalid("name") }
        self.id = id
        self.name = name
        self.widgets = widgets
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.widgetFields(["id", "name", "format", "base", "widgets", "appearance"])
        let format = try fields.read(Format.self, "format")
        guard fields.contains(Field("appearance")) == (format != .widgets1) else {
            throw WidgetStyleError.invalid("appearance")
        }
        let appearance = format != .widgets1 ? try fields.read(WidgetAppearance.self, "appearance") : nil
        guard format == Self.format(for: appearance) else { throw WidgetStyleError.invalid("fontName") }
        _ = try fields.read(Base.self, "base")
        let roles = try fields.superDecoder(forKey: Field("widgets")).widgetFields(WidgetRole.allCases.map(\.rawValue))
        var widgets = [WidgetRole: WidgetRecipe]()
        for role in WidgetRole.allCases where roles.contains(Field(role.rawValue)) {
            widgets[role] = try roles.read(WidgetRecipe.self, role.rawValue)
        }
        try self.init(id: fields.read(String.self, "id"), name: fields.read(String.self, "name"), widgets: widgets, appearance: appearance)
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.put(format, "format")
        if let appearance { try fields.put(appearance, "appearance") }
        try fields.put(base, "base")
        try fields.put(id, "id")
        try fields.put(name, "name")
        try fields.put(Dictionary(uniqueKeysWithValues: widgets.map { ($0.key.rawValue, $0.value) }), "widgets")
    }

    public func exportJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Resolve the immutable standard/1 base. Palette and contrast overrides belong to the host.
    public func resolve(_ role: WidgetRole, states: Set<WidgetState> = [],
                        reduceMotion: Bool = false) -> [String: WidgetProperty] {
        var result: [String: WidgetProperty] = [
            "face": .face(.roundedRect(radius: 8)),
            "fill": .fill(.token(role == .primaryButton ? .primary : .surface)),
            "ink": .ink(.token(role == .primaryButton ? .onPrimary : role == .destructiveButton ? .destructive : .text))
        ]
        let recipe = widgets[role]
        result.merge(recipe?.properties ?? [:]) { _, new in new }
        for state in [WidgetState.selected, .pressed, .focused, .disabled] where states.contains(state) {
            switch state {
            case .selected: result["fill"] = .fill(.token(.selection))
            case .pressed: result["offsetY"] = .offsetY(1)
            case .focused: result["ring"] = .ring(.token(.focus), width: 2)
            case .disabled: result["ink"] = .ink(.token(.muted))
            }
            result.merge(recipe?.states[state] ?? [:]) { _, new in new }
        }
        if reduceMotion || states.contains(.disabled) { result["offsetY"] = .offsetY(0) }
        return result
    }
}
