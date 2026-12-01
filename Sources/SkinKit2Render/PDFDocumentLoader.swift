import CoreGraphics
import Foundation

package enum PDFDocumentLoader {
    private static let header = Data("%PDF-".utf8)
    private static let endOfFile = Data("%%EOF".utf8)
    private static let markerSearchLength = 1024

    package static func document(from data: Data) -> CGPDFDocument? {
        // Allow a short preamble and trailing bytes, as Acrobat does.
        let leadingBytes = data.prefix(markerSearchLength)
        guard let marker = leadingBytes.range(of: header),
              let versionEnd = leadingBytes.index(marker.upperBound, offsetBy: 4, limitedBy: leadingBytes.endIndex),
              isVersionLineEnding(leadingBytes[marker.upperBound..<versionEnd]),
              data.suffix(markerSearchLength).range(of: endOfFile) != nil,
              let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGPDFDocument(provider)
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
