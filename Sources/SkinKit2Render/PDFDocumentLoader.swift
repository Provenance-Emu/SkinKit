import CoreGraphics
import Foundation

/// Opens PDF artwork after checking its file markers.
public enum PDFDocumentLoader {
    private static let header = Data("%PDF-".utf8)
    private static let endOfFile = Data("%%EOF".utf8)
    private static let headerStartWindow = 1024

    /// Returns a Core Graphics document if the data has PDF markers and Core Graphics can read it.
    public static func document(from data: Data) -> CGPDFDocument? {
        // Search backward from the usual position without capping trailing data accepted by Core Graphics.
        guard hasPDFHeader(data),
              data.range(of: endOfFile, options: .backwards) != nil,
              let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGPDFDocument(provider)
    }

    private static func hasPDFHeader(_ data: Data) -> Bool {
        // The marker may start anywhere in the window, even if it ends outside it.
        let searchEnd = data.prefix(headerStartWindow + header.count - 1).endIndex
        var searchStart = data.startIndex
        while let marker = data.range(of: header, in: searchStart..<searchEnd) {
            guard let versionEnd = data.index(marker.upperBound, offsetBy: 4, limitedBy: data.endIndex) else {
                return false
            }
            if isVersionLineEnding(data[marker.upperBound..<versionEnd]) { return true }
            searchStart = marker.upperBound
        }
        return false
    }

    private static func isVersionLineEnding(_ bytes: Data) -> Bool {
        let start = bytes.startIndex
        let major = bytes[start]
        let minor = bytes[start + 2]
        let lineEnding = bytes[start + 3]
        return bytes[start + 1] == UInt8(ascii: ".")
            && ((major == UInt8(ascii: "1") && (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(minor))
                || (major == UInt8(ascii: "2") && minor == UInt8(ascii: "0")))
            && (lineEnding == UInt8(ascii: "\r") || lineEnding == UInt8(ascii: "\n"))
    }
}
