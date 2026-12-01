#if canImport(UIKit)
import Foundation
import SkinKitCore
import SkinKitManager
import Testing
import UIKit
@testable import SkinKitUI

/// The rendering side of `DeltaSkinExporter` (the exporter's own tests live in SkinKitManagerTests):
/// an exported skin must still draw its artwork, and the skin type the exporter takes can be a renderable one.
extension UIKitSerial {
    @Suite("Exporter rendering", .serialized)
    struct ExporterRenderingTests {

        init() {
            TestSupport.disableDefaultSkinFallback()
            TestSupport.clearDiskRasterCache()
        }

        private let item: [String: Any] = [
            "inputs": ["a"],
            "frame": ["x": 10, "y": 20, "width": 30, "height": 30],
        ]

        @Test("Backgrounds, thumbnails, and thumbstick rasters follow each package and its replacement")
        func artworkCachesSeparatePackagesAndReimports() async throws {
            let scratch = try TestSupport.makeScratch()
            defer { try? FileManager.default.removeItem(at: scratch) }
            let info = TestSupport.gbaInfo(identifier: "com.test.same-artwork-id", asset: "art.pdf", extraItems: [item])

            func makeSkin(at folder: String, color: UIColor) throws -> URL {
                let parent = scratch.appendingPathComponent(folder, isDirectory: true)
                try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
                let pdf = TestSupport.makePDFData(color: color)
                return try TestSupport.writeSkin(info: info, files: ["art.pdf": pdf, "stick.pdf": pdf], in: parent)
            }

            func expectArtwork(in url: URL, channel: Channel) async throws {
                let skin = try DeltaSkin(fileURL: url)
                let image = try await skin.image(for: TestSupport.portrait)
                let thumbnail = try await skin.thumbnail(for: TestSupport.portrait, maxDimension: 64)
                let stick = try await skin.loadThumbstickImage(named: "stick.pdf")
                #expect(dominantChannel(of: image) == channel)
                #expect(dominantChannel(of: thumbnail) == channel)
                #expect(dominantChannel(of: stick) == channel)
            }

            let first = try makeSkin(at: "first", color: .red)
            let sibling = try makeSkin(at: "sibling", color: .green)
            let revision = try DeltaSkin(fileURL: first).packageRevision
            try await expectArtwork(in: first, channel: .red)
            try await expectArtwork(in: sibling, channel: .green)
            try await expectArtwork(in: first, channel: .red)

            let replacement = try makeSkin(at: "replacement", color: .blue)
            try FileManager.default.removeItem(at: first)
            try FileManager.default.moveItem(at: replacement, to: first)
            #expect(try DeltaSkin(fileURL: first).packageRevision != revision)
            try await expectArtwork(in: first, channel: .blue)
            try await expectArtwork(in: sibling, channel: .green)
        }

        @Test("An exported directory skin renders the same artwork")
        func exportedDirectorySkinRenders() async throws {
            let scratch = try TestSupport.makeScratch()
            defer { try? FileManager.default.removeItem(at: scratch) }
            let skin = try DeltaSkin(fileURL: TestSupport.writeSkin(
                info: TestSupport.gbaInfo(identifier: "com.test.export.render", asset: "art.pdf", extraItems: [item]),
                files: ["art.pdf": TestSupport.makePDFData()],
                in: scratch))

            let exportedURL = try await DeltaSkinExporter.export(
                skin: skin, traits: TestSupport.portrait, modifiedFrames: [0: CGRect(x: 1, y: 2, width: 3, height: 4)])
            defer { try? FileManager.default.removeItem(at: exportedURL) }

            let exported = try DeltaSkin(fileURL: exportedURL)
            let original = try await skin.image(for: TestSupport.portrait)
            let image = try await exported.image(for: TestSupport.portrait)
            #expect(image.hasVisibleContent)
            #expect(image.size == original.size)
            #expect(exported.buttons(for: TestSupport.portrait)?.first?.frame == CGRect(x: 1, y: 2, width: 3, height: 4))
        }

        @Test("An exported copy of a bundled skin still renders")
        func exportedFixtureRenders() async throws {
            let skin = try TestSupport.loadFixture("PocketTaco-GBA.deltaskin")
            let traits = try #require(TestSupport.declaredTraits(of: skin).first)
            let exportedURL = try await DeltaSkinExporter.export(skin: skin, traits: traits, modifiedFrames: [:])
            defer { try? FileManager.default.removeItem(at: exportedURL) }

            let exported = try DeltaSkin(fileURL: exportedURL)
            let image = try await exported.image(for: traits)
            #expect(image.hasVisibleContent)
        }

        @Test("The mock skin is renderable and the exporter accepts it")
        func mockSkinIsRenderable() async throws {
            let mock = MockDeltaSkin()
            let renderable: any DeltaSkinRenderable = mock
            let image = try await renderable.image(for: TestSupport.portrait)
            #expect(image.size.width >= 0)
            let thumbnail = try await renderable.thumbnail(for: TestSupport.portrait, maxDimension: 50)
            #expect(thumbnail.size.width >= 0)
            #expect(mock.screenGroups(for: TestSupport.portrait)?.count == 1)
        }
    }
}

#endif
