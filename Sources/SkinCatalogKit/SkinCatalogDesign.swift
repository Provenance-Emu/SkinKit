import Foundation

public struct SkinCatalogLine: Decodable, Sendable, Hashable {
    public let id: String
    public let name: String
}

/// A browse card. Each layout retains its own eligible variants and install plan.
public enum SkinCatalogDesign: Identifiable, Sendable {
    case family(SkinFamily)
    case line(SkinCatalogLine, [SkinFamily])

    public var id: String {
        switch self {
        case .family(let family): return family.id
        case .line(let line, _): return "line:" + line.id
        }
    }

    /// Preserve the incoming shelf order. The first matching layout places its line.
    public static func grouped(_ families: [SkinFamily]) -> [Self] {
        var layouts: [SkinCatalogLine: [SkinFamily]] = [:]
        var cards: [Self] = []
        for family in families {
            guard let line = family.primary.line, family.members.allSatisfy({ $0.line == line }) else {
                cards.append(.family(family))
                continue
            }
            if layouts[line] == nil { cards.append(.line(line, [])) }
            layouts[line, default: []].append(family)
        }
        return cards.map { card in
            guard case .line(let line, _) = card else { return card }
            return .line(line, layouts[line] ?? [])
        }
    }
}
