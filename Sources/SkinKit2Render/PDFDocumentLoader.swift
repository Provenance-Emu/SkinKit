import CoreGraphics
import Foundation

package enum PDFDocumentLoader {
    private static let header = Data("%PDF-".utf8)
    private static let endOfFile = Data("%%EOF".utf8)
    private static let headerStartWindow = 1024

    package static func document(from data: Data) -> CGPDFDocument? {
        // The marker may start anywhere in the window, even if it ends outside it.
        let leadingBytes = data.prefix(headerStartWindow + header.count - 1)
        // Search backward from the usual position without capping trailing data accepted by Core Graphics.
        guard let marker = leadingBytes.range(of: header),
              let versionEnd = data.index(marker.upperBound, offsetBy: 4, limitedBy: data.endIndex),
              isVersionLineEnding(data[marker.upperBound..<versionEnd]),
              data.range(of: endOfFile, options: .backwards) != nil,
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
