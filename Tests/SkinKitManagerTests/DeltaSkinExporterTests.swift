//
//  DeltaSkinExporterTests.swift
//  Ported from Provenance's PVUIBaseTests (the UIImage stub dropped).
//
//  Unit tests for DeltaSkinExporter:
//  - Patched frames are written to the exported archive.
//  - info.json is placed at the archive root (shouldKeepParent: false).
//  - edgeToEdge ↔ standard fallback logic.
//  - noItemsFound thrown for unmatched traits.
//  - The exported archive can be round-tripped through DeltaSkin(fileURL:).
//

import Foundation
import SkinKitCore
import Testing
import ZIPFoundation
@testable import SkinKitManager

// MARK: - Test fixture helpers

/// Minimal `DeltaSkinProtocol` conformer used by exporter tests.
private struct ExporterTestSkin: DeltaSkinProtocol {
    let identifier: String
    let name: String
    let gameType: DeltaSkinGameType
    let fileURL: URL
    let isDebugEnabled: Bool = false
    let keyboardOverlay: KeyboardOverlayConfig? = nil
    let jsonRepresentation: [String: Any]

    func supports(_ traits: DeltaSkinTraits) -> Bool { true }
    func screens(for traits: DeltaSkinTraits) -> [DeltaSkinScreen]? { nil }
    func screenGroups(for traits: DeltaSkinTraits) -> [DeltaSkinScreenGroup]? { nil }
    func buttons(for traits: DeltaSkinTraits) -> [DeltaSkinButton]? { nil }
    func mappingSize(for traits: DeltaSkinTraits) -> CGSize? { nil }
    func representation(for traits: DeltaSkinTraits) -> DeltaSkin.RepresentationInfo? { nil }
}

/// Builds a minimal info.json dictionary with one button item at the specified frame.
private func makeInfoJSON(
    device: String = "iphone",
    displayType: String = "standard",
    orientation: String = "portrait",
    itemX: Double = 10, itemY: Double = 20,
    itemW: Double = 50, itemH: Double = 30
) -> [String: Any] {
    [
        "name": "ExporterTest",
        "identifier": "com.test.exporter",
        "gameTypeIdentifier": "com.rileytestut.delta.game.gba",
        "debug": false,
        "representations": [
            device: [
                displayType: [
                    orientation: [
                        "assets": ["resizable": "test.pdf"],
                        "mappingSize": ["width": 414, "height": 896],
                        "translucent": false,
                        "screens": [],
                        "items": [
                            [
                                "inputs": ["a"],
                                "frame": [
                                    "x": itemX, "y": itemY,
                                    "width": itemW, "height": itemH
                                ],
                                "extendedEdges": ["top": 0, "bottom": 0, "left": 0, "right": 0]
                            ]
                        ]
                    ]
                ]
            ]
        ]
    ]
}

/// Creates a temporary directory containing a minimal info.json, returns a skin
/// pointing to it and a cleanup closure.
private func makeDirectorySkin(
    json: [String: Any],
    identifier: String = "com.test.dir"
) throws -> (skin: ExporterTestSkin, cleanup: () -> Void) {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory
        .appendingPathComponent("SkinExTest-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let infoData = try JSONSerialization.data(withJSONObject: json)
    try infoData.write(to: dir.appendingPathComponent("info.json"))
    // Placeholder asset file so the directory isn't empty
    try Data().write(to: dir.appendingPathComponent("test.pdf"))

    let skin = ExporterTestSkin(
        identifier: identifier,
        name: "Test",
        gameType: .gba,
        fileURL: dir,
        jsonRepresentation: json
    )
    return (skin, { try? fm.removeItem(at: dir) })
}

/// Returns the `items` array for the given representation path.
private func itemsFromJSON(
    _ json: [String: Any],
    tree: String = "representations",
    device: String = "iphone",
    displayType: String = "standard",
    orientation: String = "portrait"
) -> [[String: Any]]? {
    guard let reps = json[tree] as? [String: Any],
          let dev = reps[device] as? [String: Any],
          let disp = dev[displayType] as? [String: Any],
          let orient = disp[orientation] as? [String: Any],
          let items = orient["items"] as? [[String: Any]] else { return nil }
    return items
}

// MARK: - Tests

@Suite("DeltaSkinExporter")
struct DeltaSkinExporterTests {

    private let defaultTraits = DeltaSkinTraits(
        device: .iphone,
        displayType: .standard,
        orientation: .portrait
    )

    // MARK: Frame patching

    @Test("Saved edits export with a new identity across traits, alternates and game overrides")
    func exportsSavedEditsAcrossLayouts() async throws {
        var json = makeInfoJSON()
        let base = try #require(json["representations"] as? [String: [String: [String: [String: Any]]]])
        var representations = base
        let portrait = try #require(base["iphone"]?["standard"]?["portrait"])
        var landscape = portrait
        landscape["items"] = [
            ["inputs": ["b"], "frame": [30, 40, 20, 10], "customItem": "keep"],
            ["inputs": ["a"], "frame": [10, 10, 20, 20]]
        ]
        representations["iphone"]?["standard"]?["landscape"] = landscape
        representations["ipad"] = base["iphone"]
        json["representations"] = representations
        json["altRepresentations"] = base
        json["gameOverrides"] = ["Metroid": base]
        json["customTopLevel"] = ["keep": true]

        let fm = FileManager.default
        let (testSkin, cleanup) = try makeDirectorySkin(json: json)
        defer { cleanup() }
        let originalAsset = Data([63, 21, 32])
        try originalAsset.write(to: testSkin.fileURL.appendingPathComponent("test.pdf"))
        let sourceURL = fm.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).deltaskin")
        defer { try? fm.removeItem(at: sourceURL) }
        try fm.zipItem(at: testSkin.fileURL, to: sourceURL, shouldKeepParent: false)
        let source = try DeltaSkin(fileURL: sourceURL)

        let editsDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: editsDir) }
        let edits = DeltaSkinLayoutEdits(editsDirectory: editsDir)
        let button = "\(source.identifier)-button-0"
        try edits.setEdit(
            .init(dx: 5, dy: -3, scale: 2), forButton: button,
            skinIdentifier: source.identifier, traitKey: "iphone.standard.portrait"
        )
        try edits.setEdit(
            .init(dx: -5, dy: 7, scale: 0.5), forButton: button,
            skinIdentifier: source.identifier, traitKey: "iphone.edgeToEdge.landscape"
        )

        let outputURL = try await DeltaSkinExporter.export(skin: source, layoutEdits: edits)
        defer { try? fm.removeItem(at: outputURL) }
        #expect(outputURL.pathExtension == "deltaskin")
        #expect(outputURL.lastPathComponent.hasPrefix("\(sourceURL.deletingPathExtension().lastPathComponent)-edited-"))

        let exported = try DeltaSkin(fileURL: outputURL)
        #expect(exported.identifier == "com.test.exporter.edited")
        #expect(exported.name == "ExporterTest (edited)")
        let patchedJSON = exported.jsonRepresentation
        #expect(patchedJSON["customTopLevel"] as? [String: Bool] == ["keep": true])
        let gameOverrides = try #require(patchedJSON["gameOverrides"] as? [String: [String: Any]])
        let metroid = try #require(gameOverrides["Metroid"])

        let expectedPortrait = ["x": -10.0, "y": 2.0, "width": 100.0, "height": 60.0]
        let originalPortrait = ["x": 10.0, "y": 20.0, "width": 50.0, "height": 30.0]
        #expect(itemsFromJSON(patchedJSON)?.first?["frame"] as? [String: Double] == expectedPortrait)
        #expect(itemsFromJSON(patchedJSON, tree: "altRepresentations")?.first?["frame"] as? [String: Double] == expectedPortrait)
        #expect(itemsFromJSON(["representations": metroid])?.first?["frame"] as? [String: Double] == expectedPortrait)
        #expect(itemsFromJSON(patchedJSON, displayType: "edgeToEdge")?.first?["frame"] as? [String: Double] == originalPortrait)
        #expect(itemsFromJSON(patchedJSON, device: "ipad")?.first?["frame"] as? [String: Double] == originalPortrait)

        let exportedLandscape = try #require(itemsFromJSON(patchedJSON, displayType: "edgeToEdge", orientation: "landscape"))
        #expect(exportedLandscape[0]["frame"] as? [Double] == [30, 49.5, 10, 5])
        #expect(exportedLandscape[0]["customItem"] as? String == "keep")
        #expect(exportedLandscape[1]["frame"] as? [Double] == [10, 10, 20, 20])
        #expect(itemsFromJSON(patchedJSON, orientation: "landscape")?.first?["frame"] as? [Double] == [30, 40, 20, 10])

        let archive = try Archive(url: outputURL, accessMode: .read)
        let entry = try #require(archive["test.pdf"])
        var asset = Data()
        _ = try archive.extract(entry) { asset.append($0) }
        #expect(asset == originalAsset)
        let untouchedSource = try DeltaSkin(fileURL: sourceURL)
        #expect(untouchedSource.identifier == source.identifier)
        #expect(itemsFromJSON(untouchedSource.jsonRepresentation)?.first?["frame"] as? [String: Double] == originalPortrait)
    }

    @Test("Patched frame is present in the exported archive")
    func exportedFrameMatchesPatch() async throws {
        let json = makeInfoJSON()
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.patch")
        defer { cleanup() }

        let newFrame = CGRect(x: 99, y: 88, width: 77, height: 66)
        let outputURL = try await DeltaSkinExporter.export(
            skin: skin,
            traits: defaultTraits,
            modifiedFrames: [0: newFrame]
        )
        defer { try? FileManager.default.removeItem(at: outputURL) }

        // Round-trip through DeltaSkin to confirm the archive is valid and readable
        let loaded = try DeltaSkin(fileURL: outputURL)
        let items = try #require(itemsFromJSON(loaded.jsonRepresentation))
        #expect(items.count == 1)
        let frame = try #require(items[0]["frame"] as? [String: Any])
        #expect((frame["x"] as? Double) == 99)
        #expect((frame["y"] as? Double) == 88)
        #expect((frame["width"] as? Double) == 77)
        #expect((frame["height"] as? Double) == 66)
    }

    @Test("Unmodified items retain their original frame after export")
    func unmodifiedFrameIsPreserved() async throws {
        let json = makeInfoJSON(itemX: 5, itemY: 10, itemW: 40, itemH: 25)
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.preserve")
        defer { cleanup() }

        let outputURL = try await DeltaSkinExporter.export(
            skin: skin,
            traits: defaultTraits,
            modifiedFrames: [:]
        )
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let loaded = try DeltaSkin(fileURL: outputURL)
        let items = try #require(itemsFromJSON(loaded.jsonRepresentation))
        let frame = try #require(items[0]["frame"] as? [String: Any])
        #expect((frame["x"] as? Double) == 5)
        #expect((frame["y"] as? Double) == 10)
        #expect((frame["width"] as? Double) == 40)
        #expect((frame["height"] as? Double) == 25)
    }

    // MARK: Archive structure

    @Test("Exported archive is loadable by DeltaSkin(fileURL:)")
    func exportedArchiveIsLoadable() async throws {
        let json = makeInfoJSON()
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.loadable")
        defer { cleanup() }

        let outputURL = try await DeltaSkinExporter.export(
            skin: skin,
            traits: defaultTraits,
            modifiedFrames: [:]
        )
        defer { try? FileManager.default.removeItem(at: outputURL) }

        // DeltaSkin(fileURL:) reads info.json from archive["info.json"] —
        // this succeeds only if info.json is at the zip root (shouldKeepParent: false).
        #expect(throws: Never.self) {
            _ = try DeltaSkin(fileURL: outputURL)
        }
    }

    // MARK: edgeToEdge ↔ standard fallback

    @Test("edgeToEdge traits fall back to standard representation when edgeToEdge is absent")
    func edgeToEdgeFallsBackToStandard() async throws {
        // JSON only has "standard" — requesting edgeToEdge should fall back
        let json = makeInfoJSON(displayType: "standard")
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.e2e")
        defer { cleanup() }

        let e2eTraits = DeltaSkinTraits(device: .iphone, displayType: .edgeToEdge, orientation: .portrait)
        let newFrame = CGRect(x: 55, y: 44, width: 33, height: 22)
        let outputURL = try await DeltaSkinExporter.export(
            skin: skin,
            traits: e2eTraits,
            modifiedFrames: [0: newFrame]
        )
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let loaded = try DeltaSkin(fileURL: outputURL)
        // The fallback patches the "standard" slot
        let items = try #require(itemsFromJSON(loaded.jsonRepresentation, displayType: "standard"))
        let frame = try #require(items[0]["frame"] as? [String: Any])
        #expect((frame["x"] as? Double) == 55)
    }

    @Test("standard traits fall back to edgeToEdge representation when standard is absent")
    func standardFallsBackToEdgeToEdge() async throws {
        let json = makeInfoJSON(displayType: "edgeToEdge")
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.std-fallback")
        defer { cleanup() }

        let newFrame = CGRect(x: 1, y: 2, width: 3, height: 4)
        let outputURL = try await DeltaSkinExporter.export(
            skin: skin,
            traits: defaultTraits, // standard
            modifiedFrames: [0: newFrame]
        )
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let loaded = try DeltaSkin(fileURL: outputURL)
        let items = try #require(itemsFromJSON(loaded.jsonRepresentation, displayType: "edgeToEdge"))
        let frame = try #require(items[0]["frame"] as? [String: Any])
        #expect((frame["x"] as? Double) == 1)
    }

    // MARK: Error cases

    @Test("noItemsFound thrown when no representation matches the requested traits")
    func errorThrownForUnmatchedTraits() async throws {
        // JSON only has iphone/standard/portrait; requesting ipad should throw
        let json = makeInfoJSON(device: "iphone")
        let (skin, cleanup) = try makeDirectorySkin(json: json, identifier: "com.test.err")
        defer { cleanup() }

        let ipadTraits = DeltaSkinTraits(device: .ipad, displayType: .standard, orientation: .portrait)

        var caught: Error?
        do {
            _ = try await DeltaSkinExporter.export(
                skin: skin,
                traits: ipadTraits,
                modifiedFrames: [0: CGRect(x: 0, y: 0, width: 10, height: 10)]
            )
        } catch {
            caught = error
        }
        #expect(caught is DeltaSkinExportError)
    }

    @Test("Error thrown when representations key is absent from JSON")
    func errorThrownForMissingRepresentations() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("SkinExTestNoRep-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: dir) }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let badJSON: [String: Any] = ["name": "Bad", "identifier": "com.test.bad"]
        let infoData = try JSONSerialization.data(withJSONObject: badJSON)
        try infoData.write(to: dir.appendingPathComponent("info.json"))

        let skin = ExporterTestSkin(
            identifier: "com.test.bad",
            name: "Bad",
            gameType: .gba,
            fileURL: dir,
            jsonRepresentation: badJSON
        )

        var caught: Error?
        do {
            _ = try await DeltaSkinExporter.export(
                skin: skin,
                traits: defaultTraits,
                modifiedFrames: [:]
            )
        } catch {
            caught = error
        }
        #expect(caught is DeltaSkinExportError)
    }
}
