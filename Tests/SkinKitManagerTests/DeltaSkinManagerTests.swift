import Foundation
import SkinCatalogKit
import SkinKitCore
import Testing
import ZIPFoundation
@testable import SkinKitManager

/// Import, scan, list, delete and the persisted path index, on fixture skins in a temp directory.
@Suite("DeltaSkinManager")
final class DeltaSkinManagerTests {
    private let scratch: URL
    private let skinsDirectory: URL
    private let defaults: UserDefaults
    private let cleanupDefaults: () -> Void

    init() throws {
        scratch = try TestSupport.makeScratch("DeltaSkinManagerTests")
        skinsDirectory = scratch.appendingPathComponent("DeltaSkins", isDirectory: true)
        (defaults, cleanupDefaults) = TestSupport.makeDefaults()
    }

    deinit {
        try? FileManager.default.removeItem(at: scratch)
        cleanupDefaults()
    }

    private func makeManager(bundled: [URL] = [], scanExtensions: Set<String>? = nil) -> DeltaSkinManager {
        var configuration = DeltaSkinManager.Configuration(skinsDirectory: skinsDirectory, bundledSkinLocations: { bundled })
        if let scanExtensions { configuration.directoryScanExtensions = scanExtensions }
        let manager = DeltaSkinManager(
            configuration: configuration,
            selectionManager: DeltaSkinSelectionManager(preferences: DeltaSkinPreferences(defaults: defaults))
        )
        manager.overrideRegistry = SkinSystemOverrideRegistry()
        return manager
    }

    private func identifiers(_ manager: DeltaSkinManager) async throws -> [String] {
        try await manager.availableSkins(forceRescan: true).map(\.identifier).sorted()
    }

    // MARK: - Import / list / delete

    @Test("Imports a directory skin and a zipped skin, then lists both")
    func importsAndLists() async throws {
        let manager = makeManager()
        #expect(try await identifiers(manager) == [])

        try await manager.importSkin(from: TestSupport.fixtureURL("GBA-Test"))
        let zipped = try TestSupport.zippedFixture("Backbone-NES", into: scratch)
        try await manager.importSkin(from: zipped)

        #expect(try await identifiers(manager) == ["com.provenance.defaultskins.backbone.nes", "com.provenance.test.gba"])
        #expect(FileManager.default.fileExists(atPath: skinsDirectory.appendingPathComponent("GBA-Test.deltaskin").path))
        #expect(FileManager.default.fileExists(atPath: skinsDirectory.appendingPathComponent("Backbone-NES.deltaskin").path))
    }

    @Test("loadedSkins is up to date when importSkin returns")
    @MainActor
    func importPublishesLoadedSkins() async throws {
        let manager = makeManager()
        try await manager.importSkin(from: TestSupport.fixtureURL("N64-Test"))
        #expect(manager.loadedSkins.map(\.identifier) == ["com.provenance.test.n64"])
        #expect(manager.skinsAreLoaded)
    }

    @Test("A late publication from an older scan cannot undo a newer import")
    @MainActor
    func lateScanDoesNotOverwriteNewerSnapshot() throws {
        let manager = makeManager()
        let imported = try DeltaSkin(fileURL: TestSupport.fixtureURL("GBA-Test"))
        manager.publishScannedSkins([imported], generation: 2)
        manager.publishScannedSkins([], generation: 1)
        #expect(manager.loadedSkins.map(\.identifier) == [imported.identifier])
    }

    @Test("A file that is not a skin is rejected and removed again")
    func rejectsGarbage() async throws {
        let manager = makeManager()
        let junk = scratch.appendingPathComponent("junk.deltaskin")
        try Data("not a zip".utf8).write(to: junk)

        await #expect(throws: (any Error).self) {
            try await manager.importSkin(from: junk)
        }
        #expect(!FileManager.default.fileExists(atPath: skinsDirectory.appendingPathComponent("junk.deltaskin").path))
        #expect(try await identifiers(manager) == [])
    }

    @Test("Reimporting a skin at the same name replaces both a folder and an archive")
    func reimportReplaces() async throws {
        let manager = makeManager()
        let fixture = try TestSupport.fixtureURL("GBA-Test")
        try await manager.importSkin(from: fixture)
        try await manager.importSkin(from: fixture)
        let archive = try TestSupport.zippedFixture("GBA-Test", into: scratch)
        try await manager.importSkin(from: archive)
        let installed = skinsDirectory.appendingPathComponent(archive.lastPathComponent)
        #expect(try installed.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true)
        #expect(try await identifiers(manager) == ["com.provenance.test.gba"])
    }

    @Test("Two fullscreen button editor exports replace one edited package and preserve its original")
    func reimportReplacesFullscreenEditorRevision() async throws {
        let manager = makeManager()
        let source = try TestSupport.zippedFixture("Backbone-NES", into: scratch)
        let original = try DeltaSkin(fileURL: source)
        let traits = DeltaSkinTraits(device: .iphone, displayType: .standard, orientation: .landscape)
        let frame = try #require(original.buttons(for: traits)?.first?.frame)
        let firstFrame = frame.offsetBy(dx: 1, dy: 2)
        let revisedFrame = frame.offsetBy(dx: 5, dy: 7)
        let editedID = original.identifier + ".edited"
        try await manager.importSkin(from: source)
        let installedOriginal = skinsDirectory.appendingPathComponent(source.lastPathComponent)
        let originalBytes = try Data(contentsOf: installedOriginal)

        // This overload is used by DeltaSkinEditorViewModel's fullscreen export.
        let firstArchive = try await DeltaSkinExporter.export(skin: original, traits: traits, modifiedFrames: [0: firstFrame])
        defer { try? FileManager.default.removeItem(at: firstArchive) }
        let revisedArchive = try await DeltaSkinExporter.export(skin: original, traits: traits, modifiedFrames: [0: revisedFrame])
        defer { try? FileManager.default.removeItem(at: revisedArchive) }
        #expect(firstArchive != revisedArchive)
        #expect(firstArchive.lastPathComponent == revisedArchive.lastPathComponent)

        try await manager.importSkin(from: firstArchive)
        let first = try #require(try await manager.skin(withIdentifier: editedID))
        #expect(first.buttons(for: traits)?.first?.frame == firstFrame)
        #expect(first.jsonRepresentation["skinKitEditedFrom"] as? String == original.identifier)
        try await manager.importSkin(from: revisedArchive)

        let revised = try #require(try await manager.skin(withIdentifier: editedID))
        #expect(first.buttons(for: traits)?.first?.frame == firstFrame)
        #expect(revised.fileURL == first.fileURL)
        #expect(revised.buttons(for: traits)?.first?.frame == revisedFrame)

        let lastFrame = frame.offsetBy(dx: 9, dy: 11)
        let editedAgain = try await DeltaSkinExporter.export(skin: revised, traits: traits, modifiedFrames: [0: lastFrame])
        defer { try? FileManager.default.removeItem(at: editedAgain) }
        try await manager.importSkin(from: editedAgain)
        let latest = try #require(try await manager.skin(withIdentifier: editedID))
        #expect(latest.fileURL == first.fileURL)
        #expect(latest.buttons(for: traits)?.first?.frame == lastFrame)
        #expect(try await manager.availablePackages().count == 2)
        #expect(try Data(contentsOf: installedOriginal) == originalBytes)
    }

    @Test("Managed editor fingerprints are opaque and survive app-container remapping")
    func editorSourceFingerprintIsPortable() {
        let firstRoot = URL(fileURLWithPath: "/host/a/Documents", isDirectory: true)
        let movedRoot = URL(fileURLWithPath: "/host/b/Documents", isDirectory: true)
        let first = firstRoot.appendingPathComponent("DeltaSkins/one.deltaskin")
        let moved = movedRoot.appendingPathComponent("DeltaSkins/one.deltaskin")
        let sibling = firstRoot.appendingPathComponent("DeltaSkins/two.deltaskin")
        let fingerprint = DeltaSkinExporter.sourcePackageFingerprint(for: first, documentsDirectory: firstRoot)
        #expect(fingerprint.count == 64)
        #expect(fingerprint.allSatisfy { $0.isHexDigit })
        #expect(fingerprint == DeltaSkinExporter.sourcePackageFingerprint(for: moved, documentsDirectory: movedRoot))
        #expect(fingerprint != DeltaSkinExporter.sourcePackageFingerprint(for: sibling, documentsDirectory: firstRoot))
    }

    @Test("Separate same-identifier source packages retain independent editor revisions", arguments: [false, true])
    func editedExportsKeepSourcePackagesIndependent(useSameRelativeNames: Bool) async throws {
        let firstFolder = scratch.appendingPathComponent("first/Documents/DeltaSkins", isDirectory: true)
        let secondFolder = scratch.appendingPathComponent("second/Documents/DeltaSkins", isDirectory: true)
        try FileManager.default.createDirectory(at: firstFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondFolder, withIntermediateDirectories: true)
        let first = try DeltaSkin(fileURL: TestSupport.zippedFixture("Backbone-NES", into: firstFolder, as: "first.deltaskin"))
        let secondName = useSameRelativeNames ? "first.deltaskin" : "second.deltaskin"
        let second = try DeltaSkin(fileURL: TestSupport.zippedFixture("Backbone-NES", into: secondFolder, as: secondName))
        let traits = DeltaSkinTraits(device: .iphone, displayType: .standard, orientation: .landscape)
        let frame = try #require(first.buttons(for: traits)?.first?.frame)
        let firstEdit = frame.offsetBy(dx: 2, dy: 2)
        let secondEdit = frame.offsetBy(dx: 4, dy: 4)
        let revision = frame.offsetBy(dx: 6, dy: 6)
        #expect(first.identifier == second.identifier)
        let files = try await [
            DeltaSkinExporter.export(skin: first, traits: traits, modifiedFrames: [0: firstEdit]),
            DeltaSkinExporter.export(skin: second, traits: traits, modifiedFrames: [0: secondEdit]),
            DeltaSkinExporter.export(skin: first, traits: traits, modifiedFrames: [0: revision])
        ]
        defer { for file in files { try? FileManager.default.removeItem(at: file) } }

        let manager = makeManager()
        for file in files { try await manager.importSkin(from: file) }

        let installed = try await manager.availablePackages()
        #expect(Set(installed.map { $0.fileURL.lastPathComponent }) == Set(files.prefix(2).map(\.lastPathComponent)))
        let firstInstalled = try #require(installed.first { $0.fileURL.lastPathComponent == files[0].lastPathComponent })
        let secondInstalled = try #require(installed.first { $0.fileURL.lastPathComponent == files[1].lastPathComponent })
        #expect(firstInstalled.buttons(for: traits)?.first?.frame == revision)
        #expect(secondInstalled.buttons(for: traits)?.first?.frame == secondEdit)
    }

    @Test("Saved layout revisions share a name and replace one edited package")
    func reimportSavedLayoutRevision() async throws {
        let manager = makeManager()
        let fixture = try TestSupport.zippedFixture("Backbone-NES", into: scratch)
        let original = try DeltaSkin(fileURL: fixture)
        let editedIdentifier = original.identifier + ".edited"
        let traits = DeltaSkinTraits(device: .iphone, displayType: .standard, orientation: .landscape)
        let button = try #require(original.buttons(for: traits)?.first)
        let edits = DeltaSkinLayoutEdits(editsDirectory: scratch.appendingPathComponent("edits"))
        try await manager.importSkin(from: fixture)
        let installedOriginal = skinsDirectory.appendingPathComponent(fixture.lastPathComponent)
        let originalBytes = try Data(contentsOf: installedOriginal)

        let first = try await DeltaSkinExporter.export(skin: original, layoutEdits: edits)
        defer { try? FileManager.default.removeItem(at: first.deletingLastPathComponent()) }
        try await manager.importSkin(from: first)
        let old = try #require(try await manager.skin(withIdentifier: editedIdentifier))
        #expect(old.buttons(for: traits)?.first?.frame == button.frame)

        let edit = DeltaSkinButtonEdit(dx: 9, dy: -4, scale: 1.25)
        try edits.setEdit(edit, forButton: button.id, skinIdentifier: original.identifier, traitKey: traits.layoutEditKey)
        let latest = try await DeltaSkinExporter.export(skin: original, layoutEdits: edits)
        defer { try? FileManager.default.removeItem(at: latest.deletingLastPathComponent()) }
        #expect(first != latest)
        #expect(first.lastPathComponent == latest.lastPathComponent)
        try await manager.importSkin(from: latest)

        let updated = try #require(try await manager.skin(withIdentifier: editedIdentifier))
        #expect(updated.fileURL == old.fileURL)
        #expect(updated.buttons(for: traits)?.first?.frame == edit.applying(to: button.frame))
        #expect(try Data(contentsOf: installedOriginal) == originalBytes)
        #expect(try await manager.availablePackages().count == 2)
    }

    @Test("A renamed edited share keeps its own package and can be edited again", arguments: ["deltaskin", "manicskin"])
    func renamedEditorForkPreservesOriginalRevision(packageExtension: String) async throws {
        let manager = makeManager()
        let source = try DeltaSkin(fileURL: TestSupport.zippedFixture("Backbone-NES", into: scratch))
        let traits = DeltaSkinTraits(device: .iphone, displayType: .standard, orientation: .landscape)
        let frame = try #require(source.buttons(for: traits)?.first?.frame)
        let firstFrame = frame.offsetBy(dx: 2, dy: 2)
        let first = try await DeltaSkinExporter.export(skin: source, traits: traits, modifiedFrames: [0: firstFrame])
        defer { try? FileManager.default.removeItem(at: first.deletingLastPathComponent()) }
        let forkName = "deliberate-fork.\(packageExtension)"
        let forkSource = scratch.appendingPathComponent(forkName)
        try FileManager.default.copyItem(at: first, to: forkSource)
        try await manager.importSkin(from: first)
        try await manager.importSkin(from: forkSource)
        let packages = try await manager.availablePackages()
        let canonical = try #require(packages.first { $0.fileURL.lastPathComponent == first.lastPathComponent })
        let fork = try #require(packages.first { $0.fileURL.lastPathComponent == forkName })
        #expect(canonical.identifier == fork.identifier)
        let canonicalBytes = try Data(contentsOf: canonical.fileURL)

        let newFrame = frame.offsetBy(dx: 7, dy: 7)
        let revised = try await DeltaSkinExporter.export(skin: fork, traits: traits, modifiedFrames: [0: newFrame])
        defer { try? FileManager.default.removeItem(at: revised.deletingLastPathComponent()) }
        #expect(revised.lastPathComponent == forkName)
        try await manager.importSkin(from: revised)

        let installed = try await manager.availablePackages()
        #expect(installed.count == 2)
        #expect(try Data(contentsOf: canonical.fileURL) == canonicalBytes)
        let updatedFork = try #require(installed.first { $0.fileURL.lastPathComponent == forkName })
        #expect(updatedFork.buttons(for: traits)?.first?.frame == newFrame)
    }

    @Test("An invalid replacement leaves the installed archive readable")
    func invalidReplacementPreservesInstalledSkin() async throws {
        let manager = makeManager()
        let fixture = try TestSupport.zippedFixture("GBA-Test", into: scratch)
        try await manager.importSkin(from: fixture)
        try Data("not a zip".utf8).write(to: fixture)
        await #expect(throws: (any Error).self) {
            try await manager.importSkin(from: fixture)
        }
        #expect(try await identifiers(manager) == ["com.provenance.test.gba"])
    }

    @Test("A normal skin with a colliding filename is reimported at its first installed path")
    func reimportAfterFilenameCollision() async throws {
        let manager = makeManager()
        let first = try TestSupport.zippedFixture("GBA-Test", into: scratch)
        try await manager.importSkin(from: first)
        let renamedDirectory = scratch.appendingPathComponent("renamed")
        try FileManager.default.createDirectory(at: renamedDirectory, withIntermediateDirectories: false)
        let collision = try TestSupport.zippedFixture("N64-Test", into: renamedDirectory, as: first.lastPathComponent)
        try await manager.importSkin(from: collision)
        let reopened = makeManager()
        try await reopened.importSkin(from: collision)
        let collisionSkin = try #require(try await reopened.skin(withIdentifier: "com.provenance.test.n64"))
        #expect(collisionSkin.fileURL.lastPathComponent != collision.lastPathComponent)
        try await reopened.importSkin(from: collisionSkin.fileURL)
        let files = try FileManager.default.contentsOfDirectory(at: skinsDirectory, includingPropertiesForKeys: nil)
        #expect(files.filter { $0.pathExtension == "deltaskin" }.count == 2)
        #expect(try await identifiers(manager) == ["com.provenance.test.gba", "com.provenance.test.n64"])
    }

    @Test("Import matching respects case sensitivity of the destination volume")
    func caseSensitivePackageMatching() {
        #expect(!DeltaSkinManager.importNamesMatch("Foo.deltaskin", "foo.deltaskin", caseSensitive: true))
        #expect(DeltaSkinManager.importNamesMatch("foo.deltaskin", "foo.deltaskin", caseSensitive: true))
        #expect(DeltaSkinManager.importNamesMatch("Foo.deltaskin", "foo.deltaskin", caseSensitive: false))
    }

    @Test("An authored filename never takes over a package whose collision marker names a different source")
    func authoredNameDoesNotTakeOverGeneratedDestination() async throws {
        let blocker = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "skin.deltaskin")
        let downloads = scratch.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        let unsuffixed = try TestSupport.zippedFixture("GBA-Test", into: downloads, as: "skin.deltaskin")
        let authored = try TestSupport.zippedFixture("GBA-Test", into: downloads, as: "skin-2.deltaskin")
        let manager = makeManager()
        try await manager.importSkin(from: blocker)
        try await manager.importSkin(from: unsuffixed)
        try await manager.importSkin(from: authored)

        let reopened = makeManager()
        try await reopened.importSkin(from: unsuffixed)
        try await reopened.importSkin(from: authored)
        let packages = try await reopened.availablePackages()
        let expectedFiles = ["skin-2-2.deltaskin", "skin-2.deltaskin", "skin.deltaskin"]
        #expect(packages.map { $0.fileURL.lastPathComponent } == expectedFiles)
        let installed = try #require(packages.first { $0.fileURL.lastPathComponent == "skin-2.deltaskin" })
        let authoredCopy = try #require(packages.first { $0.fileURL.lastPathComponent == "skin-2-2.deltaskin" })
        let authoredBytes = try Data(contentsOf: authoredCopy.fileURL)
        try await reopened.importSkin(from: installed.fileURL)
        let afterSelfImport = try await reopened.availablePackages()
        #expect(afterSelfImport.map { $0.fileURL.lastPathComponent } == expectedFiles)
        #expect(try Data(contentsOf: authoredCopy.fileURL) == authoredBytes)
        #expect(try await reopened.skin(withIdentifier: "com.provenance.test.gba")?.fileURL.lastPathComponent == "skin-2-2.deltaskin")
        let coldStart = makeManager()
        #expect(try await coldStart.skin(withIdentifier: "com.provenance.test.gba")?.fileURL.lastPathComponent == "skin-2-2.deltaskin")
    }

    @Test("Import markers are limited to real directories and regular files", arguments: [false, true])
    func importRejectsLinkedMarkers(linkDirectory: Bool) async throws {
        let manager = makeManager()
        let blocker = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "skin.deltaskin")
        try await manager.importSkin(from: blocker)
        let files = FileManager.default
        let markers = skinsDirectory.appendingPathComponent(".skin-import-origins", isDirectory: true)
        let unrelated = scratch.appendingPathComponent("unrelated", isDirectory: true)
        try files.createDirectory(at: unrelated, withIntermediateDirectories: false)
        let markerName = "skin-2.deltaskin"
        let sentinel = unrelated.appendingPathComponent(markerName)
        let contents = Data("Unrelated fixture".utf8)
        try contents.write(to: sentinel)
        let deletionSentinel = unrelated.appendingPathComponent(blocker.lastPathComponent)
        try contents.write(to: deletionSentinel)
        if linkDirectory {
            try files.createSymbolicLink(at: markers, withDestinationURL: unrelated)
        } else {
            try files.createDirectory(at: markers, withIntermediateDirectories: false)
            try files.createSymbolicLink(at: markers.appendingPathComponent(markerName), withDestinationURL: sentinel)
            try files.createSymbolicLink(at: markers.appendingPathComponent(blocker.lastPathComponent), withDestinationURL: deletionSentinel)
        }

        let downloads = scratch.appendingPathComponent("downloads", isDirectory: true)
        try files.createDirectory(at: downloads, withIntermediateDirectories: false)
        let collision = try TestSupport.zippedFixture("N64-Test", into: downloads, as: "skin.deltaskin")
        await #expect(throws: (any Error).self) { try await manager.importSkin(from: collision) }
        #expect(try Data(contentsOf: sentinel) == contents)
        #expect(try await manager.availablePackages().count == 1)
        try await manager.deleteSkin(at: skinsDirectory.appendingPathComponent(blocker.lastPathComponent))
        #expect(try Data(contentsOf: deletionSentinel) == contents)
    }

    @Test("Equal-length layout revisions with a shared info prefix resolve independently")
    func samePrefixLayoutRevisionsHaveDistinctCacheIdentity() async throws {
        let original = try DeltaSkin(fileURL: TestSupport.zippedFixture("Backbone-NES", into: scratch))
        let traits = DeltaSkinTraits(device: .iphone, displayType: .standard, orientation: .landscape)
        let frame = try #require(original.buttons(for: traits)?.first?.frame)
        func revision(x: CGFloat) async throws -> Data {
            var updatedFrame = frame
            updatedFrame.origin.x = x
            let archive = try await DeltaSkinExporter.export(skin: original, traits: traits, modifiedFrames: [0: updatedFrame])
            defer { try? FileManager.default.removeItem(at: archive.deletingLastPathComponent()) }
            var info = try DeltaSkin(fileURL: archive).jsonRepresentation
            info["aaaPadding"] = String(repeating: "x", count: 4096)
            return try JSONSerialization.data(withJSONObject: info, options: .sortedKeys)
        }

        let firstData = try await revision(x: 11)
        let secondData = try await revision(x: 22)
        #expect(firstData.count == secondData.count)
        #expect(firstData.prefix(4096) == secondData.prefix(4096))
        #expect(firstData != secondData)

        let package = scratch.appendingPathComponent("revised.deltaskin", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: false)
        let info = package.appendingPathComponent("info.json")
        try firstData.write(to: info, options: .atomic)
        let first = try DeltaSkin(fileURL: package)
        #expect(first.buttons(for: traits)?.first?.frame.origin.x == 11)
        try secondData.write(to: info, options: .atomic)
        let second = try DeltaSkin(fileURL: package)
        #expect(second.buttons(for: traits)?.first?.frame.origin.x == 22)
        #expect(first.buttons(for: traits)?.first?.frame.origin.x == 11)
    }

    @Test("A failed collision marker refresh restores the previous package and allows retry")
    func collisionMarkerWriteFailureRollsBackReplacement() async throws {
        let blocker = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "skin.deltaskin")
        let downloads = scratch.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        let original = downloads.appendingPathComponent("skin.deltaskin", isDirectory: true)
        try FileManager.default.copyItem(at: TestSupport.fixtureURL("GBA-Test"), to: original)
        let manager = makeManager()
        try await manager.importSkin(from: blocker)
        try await manager.importSkin(from: original)

        let installed = skinsDirectory.appendingPathComponent("skin-2.deltaskin", isDirectory: true)
        let installedInfo = installed.appendingPathComponent("info.json")
        let originalBytes = try Data(contentsOf: installedInfo)
        let incomingInfo = original.appendingPathComponent("info.json")
        var edited = try #require(JSONSerialization.jsonObject(with: originalBytes) as? [String: Any])
        edited["name"] = "Updated package after retry"
        try JSONSerialization.data(withJSONObject: edited).write(to: incomingInfo, options: .atomic)

        let markers = skinsDirectory.appendingPathComponent(".skin-import-origins", isDirectory: true)
        let marker = markers.appendingPathComponent(installed.lastPathComponent)
        let markerBytes = try Data(contentsOf: marker)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: markers.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: markers.path) }

        await #expect(throws: (any Error).self) { try await manager.importSkin(from: original) }
        #expect(try Data(contentsOf: installedInfo) == originalBytes)
        #expect(try Data(contentsOf: marker) == markerBytes)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: markers.path)
        try await makeManager().importSkin(from: original)
        #expect(try DeltaSkin(fileURL: installed).name == "Updated package after retry")
        #expect(try await manager.availablePackages(forceRescan: true).count == 2)
    }

    @Test("A collision-marked directory still reimports after a child file changes")
    func collisionDirectoryMarkerSurvivesChildChange() async throws {
        let blocker = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "skin.deltaskin")
        let downloads = scratch.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        let original = downloads.appendingPathComponent("skin.deltaskin", isDirectory: true)
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: false)
        let sourceInfo = original.appendingPathComponent("info.json")
        let fixtureInfo = try TestSupport.fixtureURL("GBA-Test").appendingPathComponent("info.json")
        try FileManager.default.copyItem(at: fixtureInfo, to: sourceInfo)
        let manager = makeManager()
        try await manager.importSkin(from: blocker)
        try await manager.importSkin(from: original)

        let installed = skinsDirectory.appendingPathComponent("skin-2.deltaskin", isDirectory: true)
        let infoURL = installed.appendingPathComponent("info.json")
        let originalInfo = try Data(contentsOf: sourceInfo)
        let blockerBytes = try Data(contentsOf: blocker)
        let attributes = try FileManager.default.attributesOfItem(atPath: installed.path)
        let installedTime = try #require(attributes[.modificationDate] as? Date)
        let creationTime = try #require(attributes[.creationDate] as? Date)
        var editedInfo = try #require(JSONSerialization.jsonObject(with: originalInfo) as? [String: Any])
        editedInfo["name"] = "Directory skin edited in place"
        try JSONSerialization.data(withJSONObject: editedInfo).write(to: infoURL, options: .atomic)
        // Advance the directory mtime as a child edit would. Backdating it before
        // creation on APFS changes the birth time, which is part of package identity.
        let changedTime = installedTime.addingTimeInterval(60)
        try FileManager.default.setAttributes([.modificationDate: changedTime], ofItemAtPath: installed.path)
        let changedAttributes = try FileManager.default.attributesOfItem(atPath: installed.path)
        let observedTime = try #require(changedAttributes[.modificationDate] as? Date)
        #expect(observedTime > installedTime)
        #expect(changedAttributes[.creationDate] as? Date == creationTime)

        let reopened = makeManager()
        try await reopened.importSkin(from: original)
        #expect(try Data(contentsOf: skinsDirectory.appendingPathComponent("skin.deltaskin")) == blockerBytes)
        #expect(try Data(contentsOf: infoURL) == originalInfo)
        let packages = try await reopened.availablePackages()
        #expect(packages.map { $0.fileURL.lastPathComponent } == ["skin-2.deltaskin", "skin.deltaskin"])
    }

    @Test("A stale collision marker cannot claim a package replaced outside the app", arguments: [false, true])
    func staleOriginDoesNotClaimReplacementPackage(asDirectory: Bool) async throws {
        let blocker = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "skin.deltaskin")
        let downloads = scratch.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        let original: URL
        if asDirectory {
            original = downloads.appendingPathComponent("skin.deltaskin", isDirectory: true)
            try FileManager.default.copyItem(at: TestSupport.fixtureURL("GBA-Test"), to: original)
        } else {
            original = try TestSupport.zippedFixture("GBA-Test", into: downloads, as: "skin.deltaskin")
        }
        let manager = makeManager()
        try await manager.importSkin(from: blocker)
        try await manager.importSkin(from: original)

        let replaced = skinsDirectory.appendingPathComponent("skin-2.deltaskin", isDirectory: asDirectory)
        let movedAway = scratch.appendingPathComponent("moved-away.deltaskin", isDirectory: asDirectory)
        try FileManager.default.moveItem(at: replaced, to: movedAway)
        try FileManager.default.copyItem(at: original, to: replaced)
        let originalIdentity = try FileManager.default.attributesOfItem(atPath: replaced.path)[.systemFileNumber] as? NSNumber

        try await makeManager().importSkin(from: original)
        try await makeManager().importSkin(from: original)
        let reopened = makeManager()
        try await reopened.importSkin(from: original)

        let retainedIdentity = try FileManager.default.attributesOfItem(atPath: replaced.path)[.systemFileNumber] as? NSNumber
        #expect(retainedIdentity == originalIdentity)
        #expect(FileManager.default.fileExists(atPath: movedAway.path))
        let packages = try await reopened.availablePackages()
        #expect(packages.map { $0.fileURL.lastPathComponent } == ["skin-2.deltaskin", "skin-3.deltaskin", "skin.deltaskin"])
    }

    @Test("Ordinary imports retain separately named packages that happen to share an identifier")
    func unrelatedPackagesWithSameIdentifierStayOnDisk() async throws {
        let manager = makeManager()
        let first = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "first.deltaskin")
        let second = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "second.deltaskin")
        try await manager.importSkin(from: first)
        try await manager.importSkin(from: second)
        for source in [first, second] {
            let installed = skinsDirectory.appendingPathComponent(source.lastPathComponent)
            #expect(try Data(contentsOf: source) == Data(contentsOf: installed))
        }
    }

    @Test("Reimporting either authored numeric sibling preserves both packages")
    func unrelatedNumberedPackageSurvivesReimport() async throws {
        let first = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "skin.deltaskin")
        let numbered = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "skin-2.deltaskin")
        let manager = makeManager()
        try await manager.importSkin(from: first)
        try await manager.importSkin(from: numbered)

        let reopened = makeManager()
        for source in [first, numbered] {
            try await reopened.importSkin(from: source)
            for expected in [first, numbered] {
                let installed = skinsDirectory.appendingPathComponent(expected.lastPathComponent)
                #expect(try Data(contentsOf: installed) == Data(contentsOf: expected))
            }
        }
    }

    @Test("An ordinary identifier ending in .edited does not make differently named copies replace each other")
    func authoredEditedIdentifiersRemainIndependent() async throws {
        let fixture = try TestSupport.fixtureURL("GBA-Test")
        let manager = makeManager()
        let names = ["author-one.deltaskin", "author-two.deltaskin"]
        for name in names {
            let source = scratch.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.copyItem(at: fixture, to: source)
            let infoURL = source.appendingPathComponent("info.json")
            var info = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: infoURL)) as? [String: Any])
            info["identifier"] = "com.provenance.test.gba.edited"
            try JSONSerialization.data(withJSONObject: info).write(to: infoURL)
            try await manager.importSkin(from: source)
        }
        for name in names {
            #expect(FileManager.default.fileExists(atPath: skinsDirectory.appendingPathComponent(name).path))
        }
    }

    @Test("Unmarked legacy-looking packages survive differently named exports and still reimport by name",
          arguments: ["", "-2"])
    func reimportPreservesUnmarkedEditedPackages(collisionSuffix: String) async throws {
        let original = try DeltaSkin(fileURL: TestSupport.fixtureURL("GBA-Test"))
        let edits = DeltaSkinLayoutEdits(editsDirectory: scratch.appendingPathComponent("edits"))
        let exported = try await DeltaSkinExporter.export(skin: original, layoutEdits: edits)
        defer { try? FileManager.default.removeItem(at: exported) }
        let legacyName = "older-skin-edited-AB12CD34" + collisionSuffix + ".deltaskin"
        let legacy = scratch.appendingPathComponent(legacyName, isDirectory: true)
        try FileManager.default.unzipItem(at: exported, to: legacy)
        let legacyInfo = legacy.appendingPathComponent("info.json")
        var info = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: legacyInfo)) as? [String: Any])
        #expect(info.removeValue(forKey: "skinKitEditedFrom") as? String == original.identifier)
        info.removeValue(forKey: "skinKitEditedSourcePackage")
        let legacyBytes = try JSONSerialization.data(withJSONObject: info)
        try legacyBytes.write(to: legacyInfo)
        let manager = makeManager()
        try await manager.importSkin(from: legacy)
        let renamed = scratch.appendingPathComponent("new-share.deltaskin")
        try FileManager.default.copyItem(at: exported, to: renamed)
        try await manager.importSkin(from: renamed)

        let installedLegacy = skinsDirectory.appendingPathComponent(legacy.lastPathComponent)
        let installedExport = skinsDirectory.appendingPathComponent(renamed.lastPathComponent)
        #expect(try Data(contentsOf: installedLegacy.appendingPathComponent("info.json")) == legacyBytes)
        #expect(try DeltaSkin(fileURL: installedExport).jsonRepresentation["skinKitEditedFrom"] as? String == original.identifier)

        info["name"] = "Updated unmarked package (edited)"
        try JSONSerialization.data(withJSONObject: info).write(to: legacyInfo)
        try await manager.importSkin(from: legacy)
        #expect(try DeltaSkin(fileURL: installedLegacy).name == "Updated unmarked package (edited)")
        #expect(try DeltaSkin(fileURL: installedExport).jsonRepresentation["skinKitEditedFrom"] as? String == original.identifier)
    }

    @Test("Catalog metadata follows the installed package when it shares a bundled identifier")
    func catalogInstallUsesInstalledPackage() async throws {
        // The configured skin is listed first, just as a bundle skin would be.
        let visible = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "existing.deltaskin")
        let manager = makeManager(bundled: [visible])
        let download = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "incoming.deltaskin")
        let entry = try TestSupport.entry(
            id: "other-catalog-id", name: "Other Catalog Name", systems: ["sg1000"],
            url: "https://example.com/other-catalog-id.deltaskin"
        )
        let installed = try await manager.installCatalogSkin(from: download, entry: entry)
        let installedURL = skinsDirectory.appendingPathComponent(download.lastPathComponent).resolvingSymlinksInPath()
        let bundledURL = visible.resolvingSymlinksInPath()
        let selectable = try await manager.availableSkins()
        let packages = try await manager.availablePackages()
        #expect(installed?.fileURL.resolvingSymlinksInPath() == installedURL)
        #expect(manager.overrideRegistry.readSidecar(for: installedURL)?.catalogEntryId == entry.id)
        #expect(manager.overrideRegistry.readSidecar(for: visible) == nil)
        #expect(selectable.map { $0.fileURL.resolvingSymlinksInPath() } == [bundledURL])
        #expect(packages.map { $0.fileURL.resolvingSymlinksInPath() } == [bundledURL, installedURL])
        let published = await MainActor.run { manager.installedPackages }
        #expect(published.map { $0.fileURL.resolvingSymlinksInPath() } == [bundledURL, installedURL])
        #expect(matchingInstalledSkin(for: entry, in: packages)?.fileURL.resolvingSymlinksInPath() == installedURL)

        let reopened = makeManager(bundled: [visible])
        #expect(try await reopened.skin(withIdentifier: "com.provenance.test.gba")?.fileURL == visible)
        await #expect(throws: DeltaSkinError.deletionNotAllowed) {
            try await manager.deleteSkin("com.provenance.test.gba")
        }
        #expect(FileManager.default.fileExists(atPath: installedURL.path))
        try await manager.deleteSkin(at: installedURL)
        #expect(try await manager.availablePackages().map(\.fileURL) == [visible])
        #expect(manager.overrideRegistry.readSidecar(for: installedURL) == nil)
        #expect(FileManager.default.fileExists(atPath: visible.path))
    }

    @Test("Catalog entries sharing a filename and identifier have independent ownership")
    func similarlyNamedCatalogInstallsKeepTheirOwnPackage() async throws {
        let manager = makeManager()
        let firstEntry = try TestSupport.entry(
            id: "entry-a", name: "Catalog A", systems: ["gba"],
            url: "https://example.com/a/shared.deltaskin"
        )
        let secondEntry = try TestSupport.entry(
            id: "entry-b", name: "Catalog B", systems: ["sg1000"],
            url: "https://example.com/b/shared.deltaskin"
        )
        let source = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.deltaskin")

        let first = try #require(try await manager.installCatalogSkin(from: source, entry: firstEntry))
        let second = try #require(try await manager.installCatalogSkin(from: source, entry: secondEntry))
        #expect(first.fileURL != second.fileURL)
        #expect(first.identifier == second.identifier)
        let secondData = try Data(contentsOf: second.fileURL)

        let reimported = try #require(try await manager.installCatalogSkin(from: source, entry: firstEntry))
        #expect(reimported.fileURL == first.fileURL)
        let packages = try await manager.availablePackages()
        #expect(packages.count == 2)
        #expect(matchingInstalledSkin(for: firstEntry, in: packages)?.fileURL == first.fileURL)
        #expect(matchingInstalledSkin(for: secondEntry, in: packages)?.fileURL == second.fileURL)
        #expect(try Data(contentsOf: second.fileURL) == secondData)
    }

    @Test("Same-stem package types keep separate sidecars and independent deletion", arguments: [false, true])
    func sameStemPackagesKeepSeparateCatalogSidecars(uppercaseExtensions: Bool) async throws {
        let manager = makeManager()
        let firstEntry = try TestSupport.entry(
            id: "sidecar-a", name: "Sidecar A", systems: ["gba"], url: "https://example.com/first.deltaskin"
        )
        let secondEntry = try TestSupport.entry(
            id: "sidecar-b", name: "Sidecar B", systems: ["sg1000"], url: "https://example.com/second.manicskin"
        )
        let firstName = uppercaseExtensions ? "shared.DELTASKIN" : "shared.deltaskin"
        let secondName = uppercaseExtensions ? "shared.MANICSKIN" : "shared.manicskin"
        let firstSource = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: firstName)
        let secondSource = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: secondName)
        let first = try #require(try await manager.installCatalogSkin(from: firstSource, entry: firstEntry))
        let legacySidecar = SkinSystemOverrideRegistry.sidecarURL(for: first.fileURL)
        #expect(legacySidecar.lastPathComponent == "shared.skinmeta")
        let second = try #require(try await manager.installCatalogSkin(from: secondSource, entry: secondEntry))
        let secondSidecar = SkinSystemOverrideRegistry.sidecarURL(for: second.fileURL)
        #expect(secondSidecar.lastPathComponent == secondName + ".skinmeta")
        let ownerExact = SkinSystemOverrideRegistry.sidecarURL(for: first.fileURL)
        #expect(ownerExact.lastPathComponent == firstName + ".skinmeta")
        #expect(!FileManager.default.fileExists(atPath: legacySidecar.path))

        let packages = try await manager.availablePackages()
        #expect(matchingInstalledSkin(for: firstEntry, in: packages)?.fileURL == first.fileURL)
        #expect(matchingInstalledSkin(for: secondEntry, in: packages)?.fileURL == second.fileURL)
        // Exercise a preexisting library where one package still owns a legacy note.
        try FileManager.default.moveItem(at: ownerExact, to: legacySidecar)
        try await manager.deleteSkin(at: second.fileURL)
        #expect(!FileManager.default.fileExists(atPath: secondSidecar.path))
        #expect(FileManager.default.fileExists(atPath: legacySidecar.path))
        #expect(manager.overrideRegistry.readSidecar(for: first.fileURL)?.catalogEntryId == firstEntry.id)

        let secondAgain = try #require(try await manager.installCatalogSkin(from: secondSource, entry: secondEntry))
        try FileManager.default.moveItem(at: ownerExact, to: legacySidecar)
        try await manager.deleteSkin(at: first.fileURL)
        #expect(!FileManager.default.fileExists(atPath: legacySidecar.path))
        #expect(manager.overrideRegistry.readSidecar(for: secondAgain.fileURL)?.catalogEntryId == secondEntry.id)
        try await manager.importSkin(from: firstSource)
        let packagesAfterDeletion = try await manager.availablePackages()
        #expect(matchingInstalledSkin(for: firstEntry, in: packagesAfterDeletion) == nil)
        #expect(matchingInstalledSkin(for: secondEntry, in: packagesAfterDeletion)?.fileURL == secondAgain.fileURL)
    }

    @Test("A manual same-stem import preserves the catalog owner’s legacy sidecar across restart")
    func ordinarySameStemImportMigratesExistingOwner() async throws {
        let entry = try TestSupport.entry(
            id: "legacy-owner", name: "Legacy owner", systems: ["sg1000"],
            url: "https://example.com/catalog-owner.deltaskin"
        )
        let ownerSource = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.deltaskin")
        let siblingSource = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.manicskin")
        let manager = makeManager()
        let owner = try #require(try await manager.installCatalogSkin(from: ownerSource, entry: entry))
        let legacySidecar = SkinSystemOverrideRegistry.sidecarURL(for: owner.fileURL)
        let originalNote = try Data(contentsOf: legacySidecar)

        try await manager.importSkin(from: siblingSource)
        let reopened = makeManager()
        let packages = try await reopened.availablePackages()
        let sibling = try #require(packages.first { $0.fileURL.lastPathComponent == siblingSource.lastPathComponent })
        let match = try #require(matchingInstalledSkin(for: entry, in: packages))
        #expect(match.fileURL == owner.fileURL)
        #expect(!FileManager.default.fileExists(atPath: legacySidecar.path))
        #expect(try Data(contentsOf: SkinSystemOverrideRegistry.sidecarURL(for: owner.fileURL)) == originalNote)
        #expect(await reopened.overrideRegistry.systemCodes(for: match) == ["sg1000"])
        #expect(await reopened.overrideRegistry.systemCodes(for: sibling).isEmpty)
    }

    @Test("A sibling cannot read or inherit another package’s stale legacy note")
    func legacyNoteRequiresMatchingSkinIdentifier() async throws {
        let entry = try TestSupport.entry(
            id: "legacy-owner", name: "Legacy owner", systems: ["sg1000"],
            url: "https://example.com/catalog-owner.deltaskin"
        )
        let ownerSource = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.deltaskin")
        let siblingSource = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "shared.manicskin")
        let manager = makeManager()
        let owner = try #require(try await manager.installCatalogSkin(from: ownerSource, entry: entry))
        let legacy = SkinSystemOverrideRegistry.sidecarURL(for: owner.fileURL)
        let exact = owner.fileURL.appendingPathExtension("skinmeta")
        try FileManager.default.copyItem(at: legacy, to: exact)
        try await manager.importSkin(from: siblingSource)

        let reopened = makeManager()
        let packages = try await reopened.availablePackages()
        let sibling = try #require(packages.first { $0.fileURL.lastPathComponent == siblingSource.lastPathComponent })
        #expect(reopened.overrideRegistry.readSidecar(for: sibling.fileURL) == nil)
        #expect(await reopened.overrideRegistry.systemCodes(for: sibling).isEmpty)
        #expect(matchingInstalledSkin(for: entry, in: packages)?.fileURL == owner.fileURL)

        try await reopened.deleteSkin(at: owner.fileURL)
        #expect(!FileManager.default.fileExists(atPath: legacy.path))
        #expect(!FileManager.default.fileExists(atPath: exact.path))
        try await reopened.importSkin(from: ownerSource)
        let remaining = try await reopened.availablePackages()
        #expect(remaining.count == 2)
        #expect(matchingInstalledSkin(for: entry, in: remaining) == nil)
    }

    @Test("A custom-extension package retains its catalog note when a same-stem standard package arrives")
    func customPackageKeepsCatalogOwnership() async throws {
        let manager = makeManager(scanExtensions: ["custom", "deltaskin"])
        let customEntry = try TestSupport.entry(
            id: "custom-owner", name: "Custom Owner", systems: ["sg1000"],
            url: "https://example.com/custom-owner.custom"
        )
        let custom = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.custom")
        let standard = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.deltaskin")
        let installed = try #require(try await manager.installCatalogSkin(from: custom, entry: customEntry))
        try await manager.importSkin(from: standard)

        let reopened = makeManager(scanExtensions: ["custom", "deltaskin"])
        let packages = try await reopened.availablePackages()
        #expect(packages.count == 2)
        #expect(matchingInstalledSkin(for: customEntry, in: packages)?.fileURL == installed.fileURL)
        #expect(SkinSystemOverrideRegistry.sidecarURL(for: installed.fileURL).lastPathComponent == "shared.custom.skinmeta")
        let unlinked = try #require(packages.first { $0.fileURL.pathExtension == "deltaskin" })
        #expect(await reopened.overrideRegistry.systemCodes(for: unlinked).isEmpty)
    }

    @Test("Replacing a preexisting same-stem pair preserves identifiable and ambiguous legacy notes", arguments: [false, true])
    func replacementPreservesPreexistingLegacySidecar(ambiguous: Bool) async throws {
        let entry = try TestSupport.entry(
            id: "previous-owner", name: "Previous Owner", systems: ["sg1000"],
            url: "https://example.com/previous-owner.deltaskin"
        )
        let source = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "shared.deltaskin")
        let manager = makeManager()
        let owner = try #require(try await manager.installCatalogSkin(from: source, entry: entry))
        let legacy = SkinSystemOverrideRegistry.sidecarURL(for: owner.fileURL)
        let legacyBytes = try Data(contentsOf: legacy)
        let siblingSource = try TestSupport.zippedFixture(ambiguous ? "GBA-Test" : "N64-Test",
                                                         into: scratch, as: "shared.manicskin")
        let siblingURL = skinsDirectory.appendingPathComponent(siblingSource.lastPathComponent)
        // Reproduce a library created before the manager anchored ownership at sibling import.
        try FileManager.default.copyItem(at: siblingSource, to: siblingURL)
        let reopened = makeManager()
        try await reopened.importSkin(from: source)

        let packages = try await reopened.availablePackages()
        #expect(packages.count == 2)
        #expect(try Data(contentsOf: legacy) == legacyBytes)
        let expected = ambiguous ? nil : owner.fileURL
        #expect(matchingInstalledSkin(for: entry, in: packages)?.fileURL == expected)
    }

    @Test("A catalog copy beside a differently named manual copy preserves deterministic gameplay selection")
    func catalogImportKeepsIndependentManualPrimary() async throws {
        let manager = makeManager()
        let manual = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "01-manual.deltaskin")
        let catalog = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "02-catalog.deltaskin")
        let entry = try TestSupport.entry(
            id: "catalog-duplicate", name: "Catalog duplicate", systems: ["sg1000"],
            url: "https://example.com/catalog-duplicate.deltaskin"
        )
        try await manager.importSkin(from: manual)
        let installed = try #require(try await manager.installCatalogSkin(from: catalog, entry: entry))
        let packages = try await manager.availablePackages()

        #expect(packages.count == 2)
        #expect(matchingInstalledSkin(for: entry, in: packages)?.fileURL == installed.fileURL)
        let primary = try await manager.skin(withIdentifier: installed.identifier)
        #expect(primary?.fileURL.lastPathComponent == manual.lastPathComponent)
    }

    @Test("A catalog update can replace its own skin when the archive identifier changes")
    func catalogInstallReplacesPreviousIdentifier() async throws {
        let manager = makeManager()
        let entry = try TestSupport.entry(
            id: "updated-catalog-entry", name: "Updated Catalog Entry", systems: ["sg1000"],
            url: "https://example.com/updated-catalog-entry.deltaskin"
        )
        let downloads = scratch.appendingPathComponent("update")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        let fileName = entry.preferredLocalDownloadFileName()
        let first = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: fileName)
        let updated = try TestSupport.zippedFixture("N64-Test", into: downloads, as: fileName)
        let firstInstall = try await manager.installCatalogSkin(from: first, entry: entry)
        let updatedInstall = try await manager.installCatalogSkin(from: updated, entry: entry)
        #expect(firstInstall?.fileURL == updatedInstall?.fileURL)
        #expect(try await identifiers(manager) == ["com.provenance.test.n64"])
        let installed = try #require(updatedInstall)
        #expect(manager.overrideRegistry.readSidecar(for: installed.fileURL)?.skinIdentifier == installed.identifier)
    }

    @Test("Matching an old scan cannot attach its sidecar to a replacement identifier at the same path")
    func catalogLinksAreScopedToPackageIdentifier() async throws {
        let manager = makeManager()
        let oldEntry = try TestSupport.entry(
            id: "original-entry", name: "Original Skin", systems: ["gba"],
            url: "https://example.com/original.deltaskin"
        )
        let original = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "package.deltaskin")
        let installed = try await manager.installCatalogSkin(from: original, entry: oldEntry)
        let oldSkin = try #require(installed)
        let replacement = try TestSupport.zippedFixture("N64-Test", into: scratch, as: "replacement.deltaskin")
        try FileManager.default.removeItem(at: oldSkin.fileURL)
        try FileManager.default.copyItem(at: replacement, to: oldSkin.fileURL)

        let packages = try await manager.availablePackages(forceRescan: true)
        let current = try #require(packages.first)
        #expect(current.fileURL == oldSkin.fileURL)
        #expect(current.identifier != oldSkin.identifier)
        // Model a view still rendering the previous scan as the new snapshot is applied.
        #expect(matchingInstalledSkin(for: oldEntry, in: [oldSkin]) != nil)
        #expect(matchingInstalledSkin(for: oldEntry, in: [current]) == nil)
        let fallback = try TestSupport.entry(
            id: current.identifier, name: "Replacement", systems: ["n64"],
            url: "https://example.com/replacement.deltaskin"
        )
        #expect(matchingInstalledSkin(for: fallback, in: [current])?.fileURL == current.fileURL)
    }

    @Test("An explicit rescan reloads sidecar changes written outside the registry")
    func refreshReloadsExternallyChangedSidecar() async throws {
        let manager = makeManager()
        let source = try TestSupport.zippedFixture("GBA-Test", into: scratch, as: "local.deltaskin")
        try await manager.importSkin(from: source)
        let installed = try #require(try await manager.availablePackages().first)
        let sidecarURL = SkinSystemOverrideRegistry.sidecarURL(for: installed.fileURL)
        let first = try TestSupport.entry(
            id: "external-a", name: "External A", systems: ["gba"], url: "https://example.com/a.deltaskin"
        )
        let second = try TestSupport.entry(
            id: "external-b", name: "External B", systems: ["gba"], url: "https://example.com/b.deltaskin"
        )

        func writeSidecar(for entry: SkinCatalogEntry) throws {
            let sidecar = SkinCatalogSidecar(
                catalogEntryId: entry.id, skinIdentifier: installed.identifier, name: entry.name,
                systems: entry.systems, gameTypeIdentifier: nil
            )
            try JSONEncoder().encode(sidecar).write(to: sidecarURL, options: .atomic)
        }

        #expect(matchingInstalledSkin(for: first, in: [installed]) == nil)
        try writeSidecar(for: first)
        await manager.reloadSkins()
        #expect(matchingInstalledSkin(for: first, in: [installed])?.fileURL == installed.fileURL)
        try writeSidecar(for: second)
        await manager.reloadSkins()
        #expect(matchingInstalledSkin(for: first, in: [installed]) == nil)
        #expect(matchingInstalledSkin(for: second, in: [installed])?.fileURL == installed.fileURL)
        try FileManager.default.removeItem(at: sidecarURL)
        await manager.reloadSkins()
        #expect(matchingInstalledSkin(for: second, in: [installed]) == nil)
    }

    @Test("Deleting a concurrently imported catalog skin leaves neither package nor sidecar")
    func concurrentCatalogDeleteLeavesNoOrphan() async throws {
        let manager = makeManager()
        let download = try TestSupport.zippedFixture("GBA-Test", into: scratch)
        let destination = skinsDirectory.appendingPathComponent(download.lastPathComponent)
        let entry = try TestSupport.entry(
            id: "catalog-gba", name: "Catalog GBA Skin", systems: ["sg1000"],
            url: "https://example.com/catalog-gba.deltaskin"
        )
        async let imported = manager.installCatalogSkin(from: download, entry: entry)
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: destination.path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(FileManager.default.fileExists(atPath: destination.path))
        try await manager.deleteSkin("com.provenance.test.gba")
        _ = try await imported
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(manager.overrideRegistry.readSidecar(for: destination) == nil)
    }

    @Test("Two files with one identifier list once")
    func duplicateIdentifiersListOnce() async throws {
        let manager = makeManager()
        let fixture = try TestSupport.fixtureURL("GBA-Test")
        try FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture, to: skinsDirectory.appendingPathComponent("A.deltaskin"))
        try FileManager.default.copyItem(at: fixture, to: skinsDirectory.appendingPathComponent("B.deltaskin"))
        #expect(try await manager.availableSkins(forceRescan: true).count == 1)
    }

    @Test("Deletes an imported skin, its sidecar, and its path index entry")
    func deletes() async throws {
        let manager = makeManager()
        try await manager.importSkin(from: TestSupport.fixtureURL("GBA-Test"))
        try await manager.importSkin(from: TestSupport.fixtureURL("N64-Test"))
        let installed = skinsDirectory.appendingPathComponent("GBA-Test.deltaskin")
        let sidecar = SkinSystemOverrideRegistry.sidecarURL(for: installed)
        try Data("{}".utf8).write(to: sidecar)

        try await manager.deleteSkin("com.provenance.test.gba")

        #expect(!FileManager.default.fileExists(atPath: installed.path))
        #expect(!FileManager.default.fileExists(atPath: sidecar.path))
        #expect(try await identifiers(manager) == ["com.provenance.test.n64"])
        let index = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: skinsDirectory.appendingPathComponent("skin_path_index.json")))
        #expect(Set(index.keys) == ["com.provenance.test.n64"])
    }

    @Test("Deleting an unknown skin throws notFound; a bundled skin throws deletionNotAllowed")
    func deleteErrors() async throws {
        let bundledSkin = try TestSupport.fixtureURL("Backbone-SNES")
        let manager = makeManager(bundled: [bundledSkin])
        _ = try await manager.availableSkins(forceRescan: true)

        do {
            try await manager.deleteSkin("com.example.missing")
            Issue.record("expected notFound")
        } catch let error as DeltaSkinError {
            #expect(error == .notFound)
        }
        do {
            try await manager.deleteSkin("com.provenance.defaultskins.backbone.snes")
            Issue.record("expected deletionNotAllowed")
        } catch let error as DeltaSkinError {
            #expect(error == .deletionNotAllowed)
        }
        #expect(FileManager.default.fileExists(atPath: bundledSkin.path))
    }

    @Test("isDeletable is true only under the skins directory")
    func isDeletable() async throws {
        let bundledSkin = try TestSupport.fixtureURL("Backbone-SNES")
        let manager = makeManager(bundled: [bundledSkin])
        try await manager.importSkin(from: TestSupport.fixtureURL("GBA-Test"))
        let skins = try await manager.availableSkins()
        let byId = Dictionary(uniqueKeysWithValues: skins.map { ($0.identifier, $0) })
        #expect(manager.isDeletable(try #require(byId["com.provenance.test.gba"])))
        #expect(!manager.isDeletable(try #require(byId["com.provenance.defaultskins.backbone.snes"])))
    }

    @Test("Bundled skins and the skins directory both list; reloadSkins picks up files added outside the manager")
    @MainActor
    func reloadsFromDisk() async throws {
        let manager = makeManager(bundled: [try TestSupport.fixtureURL("Backbone-SNES")])
        #expect(try await manager.availableSkins().map(\.identifier) == ["com.provenance.defaultskins.backbone.snes"])

        try FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: TestSupport.fixtureURL("N64-Test"), to: skinsDirectory.appendingPathComponent("N64-Test.deltaskin"))
        // Cached until a rescan is asked for.
        #expect(try await manager.availableSkins().count == 1)

        await manager.reloadSkins()
        #expect(manager.loadedSkins.map(\.identifier).sorted() == ["com.provenance.defaultskins.backbone.snes", "com.provenance.test.n64"])
    }

    @Test("loadSkin(from:) loads a skin without importing it")
    func loadSkinFromURL() async throws {
        let manager = makeManager()
        let skin = try await manager.loadSkin(from: TestSupport.fixtureURL("N64-Test"))
        #expect(skin.identifier == "com.provenance.test.n64")
        #expect(!FileManager.default.fileExists(atPath: skinsDirectory.path))
    }

    // MARK: - Scan configuration

    @Test("Provenance's scan reads .zip files in the directory, iFly's does not")
    func zipScanningFollowsTheConfiguration() async throws {
        try FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        _ = try TestSupport.zippedFixture("GBA-Test", into: skinsDirectory, as: "renamed.zip")

        #expect(try await identifiers(makeManager()) == ["com.provenance.test.gba"])

        let iFly = DeltaSkinManager(
            configuration: DeltaSkinManager.Configuration(
                skinsDirectory: skinsDirectory,
                bundledSkinLocations: { [] },
                directoryScanExtensions: DeltaSkinManager.Configuration.defaultSkinExtensions
            ),
            selectionManager: DeltaSkinSelectionManager(preferences: DeltaSkinPreferences(defaults: defaults))
        )
        #expect(try await iFly.availableSkins(forceRescan: true).isEmpty)
    }

    @Test("The Provenance and iFly presets differ in folder name and extensions")
    func presets() {
        let documents = URL(fileURLWithPath: "/docs")
        let provenance = DeltaSkinManager.Configuration.provenance(documents: documents)
        #expect(provenance.skinsDirectory.path == "/docs/DeltaSkins")
        #expect(provenance.pathIndexFileName == "skin_path_index.json")
        #expect(provenance.directoryScanExtensions == ["deltaskin", "manicskin", "zip"])

        let iFly = DeltaSkinManager.Configuration.iFly(documents: documents)
        #expect(iFly.skinsDirectory.path == "/docs/Skins")
        #expect(iFly.directoryScanExtensions == ["deltaskin", "manicskin"])
    }

    // MARK: - Path index

    @Test("The path index is JSON {identifier: path}, written after a scan")
    func pathIndexIsWritten() async throws {
        let manager = makeManager()
        try await manager.importSkin(from: TestSupport.fixtureURL("GBA-Test"))

        let data = try Data(contentsOf: skinsDirectory.appendingPathComponent("skin_path_index.json"))
        let index = try JSONDecoder().decode([String: String].self, from: data)
        #expect(index["com.provenance.test.gba"]?.hasSuffix("/GBA-Test.deltaskin") == true)
    }

    @Test("skin(withIdentifier:) resolves through the persisted index without a scan")
    func lookupUsesTheIndex() async throws {
        // A skin outside every scan location can only be found through the index.
        let outside = try TestSupport.fixtureURL("N64-Test")
        try FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        let index = ["com.provenance.test.n64": outside.path]
        try JSONEncoder().encode(index).write(to: skinsDirectory.appendingPathComponent("skin_path_index.json"))

        let manager = makeManager()
        let skin = try await manager.skin(withIdentifier: "com.provenance.test.n64")
        #expect(skin?.fileURL == outside)
    }

    @Test("A stale index entry is dropped and the lookup falls through to a scan")
    func staleIndexEntryIsDropped() async throws {
        try FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: TestSupport.fixtureURL("GBA-Test"), to: skinsDirectory.appendingPathComponent("GBA-Test.deltaskin"))
        let index = ["com.provenance.test.gba": "/nowhere/GBA-Test.deltaskin", "gone": "/nowhere/gone.deltaskin"]
        try JSONEncoder().encode(index).write(to: skinsDirectory.appendingPathComponent("skin_path_index.json"))

        let manager = makeManager()
        let skin = try await manager.skin(withIdentifier: "com.provenance.test.gba")
        #expect(skin?.fileURL.lastPathComponent == "GBA-Test.deltaskin")
        #expect(try await manager.skin(withIdentifier: "com.example.missing") == nil)
    }

    // MARK: - Selection pass-throughs

    @Test("Session and effective identifiers go through the selection manager")
    @MainActor
    func selectionPassThroughs() async throws {
        let manager = makeManager()
        let system = SkinSystemID("com.provenance.gba")

        manager.selectionManager.setSkin("com.example.system", for: system, orientation: .portrait, scope: .system)
        #expect(manager.effectiveSkinIdentifier(for: system, orientation: .portrait) == "com.example.system")
        #expect(manager.sessionSkinIdentifier(for: system, orientation: .portrait) == "com.example.system")

        manager.setSessionSkin("com.example.session", for: system, gameId: "game-1", orientation: .portrait)
        // setSessionSkin hops to the main actor; wait for it to land.
        for _ in 0..<500 where manager.selectionManager.getSessionSkin(for: system, gameId: "game-1", orientation: .portrait) == nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(manager.effectiveGameSkinIdentifier(for: system, gameId: "game-1", orientation: .portrait) == "com.example.session")
        #expect(manager.sessionSkinIdentifier(for: system, gameId: "game-1", orientation: .portrait) == "com.example.session")
        #expect(manager.effectiveGameSkinIdentifier(for: system, gameId: "game-2", orientation: .portrait) == "com.example.system")
    }
}

/// The `skins(for:)` family: Provenance's `DeltaSkinManager+SystemIdentifier`, in plain values.
@Suite("DeltaSkinManager queries")
final class DeltaSkinManagerQueryTests {
    private let scratch: URL
    private let skinsDirectory: URL
    private let defaults: UserDefaults
    private let cleanupDefaults: () -> Void

    init() throws {
        scratch = try TestSupport.makeScratch("DeltaSkinManagerQueryTests")
        skinsDirectory = scratch.appendingPathComponent("DeltaSkins", isDirectory: true)
        (defaults, cleanupDefaults) = TestSupport.makeDefaults()
    }

    deinit {
        try? FileManager.default.removeItem(at: scratch)
        cleanupDefaults()
    }

    private func makeManager(allowAutomatic: @escaping @Sendable (String) -> Bool = { _ in true }) async throws -> DeltaSkinManager {
        var configuration = DeltaSkinManager.Configuration(skinsDirectory: skinsDirectory, bundledSkinLocations: { [] })
        configuration.isAllowedInAutomaticSelection = allowAutomatic
        let manager = DeltaSkinManager(
            configuration: configuration,
            selectionManager: DeltaSkinSelectionManager(preferences: DeltaSkinPreferences(defaults: defaults))
        )
        manager.overrideRegistry = SkinSystemOverrideRegistry()
        for name in ["GBA-Test", "N64-Test", "Backbone-NES", "Backbone-SNES"] {
            try await manager.importSkin(from: TestSupport.fixtureURL(name))
        }
        return manager
    }

    @Test("skins(for:) matches the game type, and a catalog override can add a skin")
    func skinsForGameType() async throws {
        let manager = try await makeManager()
        #expect(try await manager.skins(for: .gba).map(\.identifier) == ["com.provenance.test.gba"])
        #expect(try await manager.skins(for: .sg1000, catalogSystemCodes: ["sg1000"]).isEmpty)

        // The GBA skin's catalog metadata says it is really an SG-1000 skin.
        let gbaFile = skinsDirectory.appendingPathComponent("GBA-Test.deltaskin")
        let entry = try TestSupport.entry(id: "sg", systems: ["sg1000"], url: "https://example.com/sg.deltaskin")
        try await manager.overrideRegistry.writeSidecar(for: gbaFile, entry: entry, skinIdentifier: "com.provenance.test.gba")

        #expect(try await manager.skins(for: .sg1000, catalogSystemCodes: ["sg1000"]).map(\.identifier) == ["com.provenance.test.gba"])
        #expect(try await manager.skins(for: .sg1000, catalogSystemCodes: ["mastersystem"]).isEmpty)
    }

    @Test("defaultSkin is the first by name, then identifier, that may be chosen automatically")
    func defaultSkinIsDeterministic() async throws {
        let manager = try await makeManager()
        let nes = try await manager.defaultSkin(for: .nes)
        #expect(nes?.identifier == "com.provenance.defaultskins.backbone.nes")
        #expect(try await manager.defaultSkin(for: .psx) == nil)

        let blocking = try await makeManager(allowAutomatic: { _ in false })
        #expect(try await blocking.defaultSkin(for: .nes) == nil)
    }

    @Test("selectedSkin follows the pick, and skinToUse falls back to the default")
    func selectedAndSkinToUse() async throws {
        let manager = try await makeManager()
        let system = SkinSystemID("com.provenance.snes")

        #expect(try await manager.selectedSkin(for: system, gameType: .snes) == nil)
        #expect(try await manager.skinToUse(for: system, gameType: .snes)?.identifier == "com.provenance.defaultskins.backbone.snes")

        await MainActor.run {
            manager.selectionManager.setSkin("com.provenance.test.gba", for: system, orientation: .portrait, scope: .system)
        }
        // The pick is a GBA skin, which is not a SNES skin, so it is not offered for SNES.
        #expect(try await manager.selectedSkin(for: system, gameType: .snes) == nil)

        await MainActor.run {
            manager.selectionManager.setSkin("com.provenance.defaultskins.backbone.snes", for: system, orientation: .portrait, scope: .system)
        }
        #expect(try await manager.selectedSkin(for: system, gameType: .snes)?.identifier == "com.provenance.defaultskins.backbone.snes")
    }

    @Test("A pick the app forbids auto-selecting is skipped")
    func forbiddenPickIsSkipped() async throws {
        let manager = try await makeManager(allowAutomatic: { $0 != "com.provenance.defaultskins.backbone.snes" })
        let system = SkinSystemID("com.provenance.snes")
        await MainActor.run {
            manager.selectionManager.setSkin("com.provenance.defaultskins.backbone.snes", for: system, orientation: .portrait, scope: .system)
        }
        #expect(try await manager.selectedSkin(for: system, gameType: .snes) == nil)
    }

    @Test("The string overload finds a default by Delta or Manic identifier")
    @MainActor
    func defaultSkinByIdentifierString() async throws {
        let manager = try await makeManager()
        await manager.reloadSkins()
        #expect(manager.defaultSkin(for: "com.rileytestut.delta.game.n64")?.identifier == "com.provenance.test.n64")
        #expect(manager.defaultSkin(for: "COM.RILEYTESTUT.DELTA.GAME.N64")?.identifier == "com.provenance.test.n64")
        #expect(manager.defaultSkin(for: "nope") == nil)
    }
}

/// The catalog install path from Provenance's detail view, minus the download and the view state.
@Suite("Catalog install")
final class CatalogInstallTests {
    private let scratch: URL
    private let defaults: UserDefaults
    private let cleanupDefaults: () -> Void

    init() throws {
        scratch = try TestSupport.makeScratch("CatalogInstallTests")
        (defaults, cleanupDefaults) = TestSupport.makeDefaults()
    }

    deinit {
        try? FileManager.default.removeItem(at: scratch)
        cleanupDefaults()
    }

    @Test("Imports the download and writes the .skinmeta sidecar next to it")
    func installsAndWritesSidecar() async throws {
        let manager = TestSupport.makeManager(skinsDirectory: scratch.appendingPathComponent("DeltaSkins"), defaults: defaults)
        let entry = try TestSupport.entry(
            id: "com.provenance.test.gba",
            name: "GBA Test Skin",
            systems: ["SG1000"],
            url: "https://github.com/x/y/releases/download/v1/download",
            gameTypeIdentifier: "com.rileytestut.delta.game.gba"
        )
        // The download is saved under the entry's preferred name, as Provenance does.
        let download = scratch.appendingPathComponent(entry.preferredLocalDownloadFileName())
        try FileManager.default.copyItem(at: TestSupport.fixtureURL("GBA-Test"), to: download)

        let skin = try await manager.installCatalogSkin(from: download, entry: entry)

        #expect(skin?.identifier == "com.provenance.test.gba")
        let installed = scratch.appendingPathComponent("DeltaSkins/com.provenance.test.gba.deltaskin")
        #expect(FileManager.default.fileExists(atPath: installed.path))
        let sidecar = try #require(manager.overrideRegistry.readSidecar(for: installed))
        #expect(sidecar.catalogEntryId == "com.provenance.test.gba")
        #expect(sidecar.skinIdentifier == "com.provenance.test.gba")
        #expect(sidecar.systems == ["sg1000"])
        #expect(sidecar.gameTypeIdentifier == "com.rileytestut.delta.game.gba")
    }

    @Test("An unreadable download throws and installs nothing")
    func badDownloadThrows() async throws {
        let manager = TestSupport.makeManager(skinsDirectory: scratch.appendingPathComponent("DeltaSkins"), defaults: defaults)
        let entry = try TestSupport.entry(id: "bad", systems: ["gba"], url: "https://example.com/bad.deltaskin")
        let download = scratch.appendingPathComponent(entry.preferredLocalDownloadFileName())
        try Data("html, not a skin".utf8).write(to: download)

        await #expect(throws: (any Error).self) {
            try await manager.installCatalogSkin(from: download, entry: entry)
        }
        #expect(try await manager.availableSkins(forceRescan: true).isEmpty)
    }
}
