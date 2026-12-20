import Foundation

extension WidgetStyleDocument {
    /// Bound input and inspect raw keys before Foundation coalesces equivalent spellings.
    /// The format only permits objects and scalar values. JSONDecoder checks the remaining grammar.
    public static func importJSON(_ data: Data) throws -> Self {
        guard data.count <= 65_536, !data.contains(0), String(data: data, encoding: .utf8) != nil else {
            throw WidgetStyleError.invalid("expected UTF-8 up to 64 KiB")
        }
        let decoder = JSONDecoder()
        var keys: [Set<String>] = []
        var index = data.startIndex
        var previous: UInt8?
        while index < data.endIndex {
            let byte = data[index]
            index += 1
            switch byte {
            case 9, 10, 13, 32: continue
            case 123: // {
                guard keys.count < 12 else { throw WidgetStyleError.invalid("excess nesting") }
                keys.append([])
            case 125: // }
                guard keys.popLast() != nil, previous != 44 else { throw WidgetStyleError.invalid("malformed object") }
            case 91: throw WidgetStyleError.invalid("unexpected array")
            case 34: // quoted string
                try inspectString(data, index: &index, previous: previous, keys: &keys)
            default: break
            }
            previous = byte
        }
        return try decoder.decode(Self.self, from: data)
    }

    private static func inspectString(_ data: Data, index: inout Int, previous: UInt8?,
                                      keys: inout [Set<String>]) throws {
        let start = index - 1
        try skipString(data, index: &index)
        if previous == 123 || previous == 44 {
            let key = try JSONDecoder().decode(String.self, from: data[start..<index])
            guard !keys.isEmpty, keys[keys.count - 1].insert(key).inserted else {
                throw WidgetStyleError.duplicate(key)
            }
        }
    }

    private static func skipString(_ data: Data, index: inout Int) throws {
        while index < data.endIndex, data[index] != 34 {
            if data[index] == 92 { index += 1 }
            index += 1
        }
        guard index < data.endIndex else { throw WidgetStyleError.invalid("unterminated string") }
        index += 1
    }
}
