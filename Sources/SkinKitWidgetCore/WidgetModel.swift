import Foundation
import SkinKit2Core

public enum WidgetRole: String, CaseIterable, Sendable {
    case panel, actionTile, primaryButton, secondaryButton, destructiveButton, tab, badge
}

public enum WidgetState: String, CaseIterable, Sendable {
    case selected, pressed, focused, disabled
}

public enum WidgetToken: String, Sendable, CaseIterable {
    case surface, text, selection, accent, focus, primary, onPrimary, destructive, muted
}

public enum WidgetColor: Equatable, Sendable, Codable {
    case token(WidgetToken)
    case hex(String)

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        if value.first == "$", let token = WidgetToken(rawValue: String(value.dropFirst())) {
            self = .token(token)
        } else {
            self = .hex(value)
            try validate("color")
        }
    }

    func validate(_ path: String) throws {
        if case .hex(let value) = self {
            guard [7, 9].contains(value.utf8.count), value.first == "#",
                  value.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                throw WidgetStyleError.invalid(path + ": expected a token or #RRGGBB[AA]")
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .token(let token): try container.encode("$" + token.rawValue)
        case .hex(let value): try container.encode(value)
        }
    }
}

public enum WidgetFace: Equatable, Sendable, Codable {
    case rectangle, capsule, roundedRect(radius: Double)

    public init(from decoder: Decoder) throws {
        let fields = try decoder.widgetFields(["shape", "radius"])
        switch try fields.read(String.self, "shape") {
        case "rectangle" where fields.allKeys.count == 1: self = .rectangle
        case "capsule" where fields.allKeys.count == 1: self = .capsule
        case "roundedRect": self = .roundedRect(radius: try fields.read(Double.self, "radius"))
        default: throw WidgetStyleError.invalid("face: invalid shape or unexpected radius")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        switch self {
        case .rectangle: try fields.put("rectangle", "shape")
        case .capsule: try fields.put("capsule", "shape")
        case .roundedRect(let radius):
            try fields.put("roundedRect", "shape")
            try fields.put(radius, "radius")
        }
    }
}

/// A property replaces the previous value as a unit. Patches cannot contain other states.
public enum WidgetProperty: Equatable, Sendable {
    case face(WidgetFace)
    case fill(WidgetColor)
    case ink(WidgetColor)
    case material(Skin2MaterialName, intensity: Double)
    case ring(WidgetColor, width: Double)
    case offsetY(Double)

    var key: String {
        switch self {
        case .face: return "face"
        case .fill: return "fill"
        case .ink: return "ink"
        case .material: return "material"
        case .ring: return "ring"
        case .offsetY: return "offsetY"
        }
    }

    func validate(_ path: String) throws {
        func check(_ number: Double, _ range: ClosedRange<Double>) throws {
            guard number.isFinite, range.contains(number) else {
                throw WidgetStyleError.invalid(path + ": expected \(range)")
            }
        }
        switch self {
        case .face(.roundedRect(let radius)): try check(radius, 0...32)
        case .face: break
        case .fill(let color), .ink(let color): try color.validate(path)
        case .material(_, let intensity): try check(intensity, 0...1)
        case .ring(let color, let width):
            try color.validate(path)
            try check(width, 1...4)
        case .offsetY(let value): try check(value, 0...2)
        }
    }
}

public enum WidgetStyleError: Error, Equatable, Sendable {
    case invalid(String)
    case duplicate(String)
}

public struct WidgetRecipe: Equatable, Sendable {
    public let properties: [String: WidgetProperty]
    public let states: [WidgetState: [String: WidgetProperty]]

    init(_ entries: [WidgetEntry], path: String) throws {
        var values = [String: WidgetProperty]()
        var states = [WidgetState: [String: WidgetProperty]]()
        for entry in entries {
            switch entry {
            case .property(let value):
                try Self.add(value, to: &values, path: path)
            case .when(let state, let patch):
                let key = path + ".states." + state.rawValue
                guard states[state] == nil else { throw WidgetStyleError.duplicate(key) }
                var fields = [String: WidgetProperty]()
                for value in patch { try Self.add(value, to: &fields, path: key) }
                states[state] = fields
            }
        }
        properties = values
        self.states = states
    }

    private static func add(_ value: WidgetProperty, to fields: inout [String: WidgetProperty], path: String) throws {
        let key = path + "." + value.key
        guard fields[value.key] == nil else { throw WidgetStyleError.duplicate(key) }
        try value.validate(key)
        fields[value.key] = value
    }
}

public enum WidgetEntry {
    case property(WidgetProperty)
    case when(WidgetState, [WidgetProperty])
}

@resultBuilder public enum WidgetBuilder {
    public static func buildBlock(_ roles: WidgetDefinition...) -> [WidgetDefinition] { roles }
}

@resultBuilder public enum RecipeBuilder {
    public static func buildExpression(_ property: WidgetProperty) -> WidgetEntry { .property(property) }
    public static func buildExpression(_ entry: WidgetEntry) -> WidgetEntry { entry }
    public static func buildBlock(_ entries: WidgetEntry...) -> [WidgetEntry] { entries }
}

@resultBuilder public enum PatchBuilder {
    public static func buildBlock(_ properties: WidgetProperty...) -> [WidgetProperty] { properties }
}

// The public DSL uses the same capitalized constructors as the design spec.
// swiftlint:disable:next identifier_name
public func When(_ state: WidgetState, @PatchBuilder _ content: () -> [WidgetProperty]) -> WidgetEntry {
    .when(state, content())
}

public struct WidgetDefinition {
    let role: WidgetRole
    let entries: [WidgetEntry]

    public init(_ role: WidgetRole, @RecipeBuilder _ content: () -> [WidgetEntry]) {
        self.role = role
        entries = content()
    }
}

// Swift authoring vocabulary. Each expression creates data, never an executable view.
// swiftlint:disable identifier_name
public func Widget(_ role: WidgetRole, @RecipeBuilder _ content: () -> [WidgetEntry]) -> WidgetDefinition {
    WidgetDefinition(role, content)
}

public func Face(_ face: WidgetFace) -> WidgetProperty { .face(face) }
public func Fill(_ color: WidgetColor) -> WidgetProperty { .fill(color) }
public func Ink(_ color: WidgetColor) -> WidgetProperty { .ink(color) }
public func Material(_ name: Skin2MaterialName, intensity: Double) -> WidgetProperty {
    .material(name, intensity: intensity)
}
public func Ring(_ color: WidgetColor, width: Double) -> WidgetProperty { .ring(color, width: width) }
public func OffsetY(_ points: Double) -> WidgetProperty { .offsetY(points) }
// swiftlint:enable identifier_name
