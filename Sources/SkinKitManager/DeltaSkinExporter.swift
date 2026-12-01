import Foundation
import CryptoKit
import ZIPFoundation
import SkinKitCore

// MARK: - Errors

@frozen public enum DeltaSkinExportError: LocalizedError {
    case invalidJSON
    case noItemsFound(device: String, displayType: String, orientation: String)
    case archiveCreationFailed(underlying: Error)
    case unzipFailed(underlying: Error)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "Failed to serialize modified skin JSON."
        case .noItemsFound(let d, let dt, let o):
            return "No button items found for \(d)/\(dt)/\(o). The skin may not support this configuration."
        case .archiveCreationFailed(let underlying):
            return "Failed to create the .deltaskin archive: \(underlying.localizedDescription)"
        case .unzipFailed(let underlying):
            return "Failed to extract the original skin archive: \(underlying.localizedDescription)"
        }
    }
}

// MARK: - Exporter

/// Exports a modified copy of a DeltaSkin with updated button frame positions.
///
/// The original file is never modified. Each revision has a stable filename
/// in a separate temporary directory so it can be shared and reimported.
public struct DeltaSkinExporter {
    static let editedIdentifierSuffix = ".edited"
    private static let editedSourceKey = "skinKitEditedFrom"
    private static let sourcePackageKey = "skinKitEditedSourcePackage"

    private static func isLayoutEditsExport(_ skin: any DeltaSkinProtocol) -> Bool {
        guard let source = skin.jsonRepresentation[editedSourceKey] as? String,
              let fingerprint = skin.jsonRepresentation[sourcePackageKey] as? String,
              fingerprint.utf8.count == 64,
              fingerprint.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return false }
        return !source.isEmpty && skin.identifier == source + editedIdentifierSuffix
    }

    /// Export a separate edited skin with `modifiedFrames` applied to the selected traits.
    ///
    /// - Parameters:
    ///   - skin: Source skin (only `fileURL` and `jsonRepresentation` are used).
    ///   - traits: Selects which representation's items to patch.
    ///   - modifiedFrames: Button index → new CGRect in mappingSize-unit coordinates.
    /// - Returns: URL of the edited skin package in the temp directory.
    public static func export(
        skin: any DeltaSkinProtocol,
        traits: DeltaSkinTraits,
        modifiedFrames: [Int: CGRect]
    ) async throws -> URL {
        var jsonDict = editedJSON(for: skin)
        try patchItems(&jsonDict, traits: traits, modifiedFrames: modifiedFrames)
        return try writeArchive(from: skin, with: jsonDict)
    }

    /// Export a separate classic skin with the saved moves and scales applied to every edited trait.
    /// Base, alternate and game layouts share the same trait and button keys in the edit store.
    public static func export(
        skin: any DeltaSkinProtocol,
        layoutEdits: DeltaSkinLayoutEdits
    ) async throws -> URL {
        let document = layoutEdits.document(for: skin.identifier)
        var json = editedJSON(for: skin)
        for key in ["representations", "altRepresentations"] {
            if let tree = json[key] as? [String: Any] {
                json[key] = applying(document, to: tree)
            }
        }
        if let overrides = json["gameOverrides"] as? [String: Any] {
            json["gameOverrides"] = overrides.mapValues { value -> Any in
                guard let tree = value as? [String: Any] else { return value }
                return applying(document, to: tree)
            }
        }
        return try writeArchive(from: skin, with: json)
    }

    // MARK: - Private helpers

    private static func editedJSON(for skin: any DeltaSkinProtocol) -> [String: Any] {
        var json = skin.jsonRepresentation
        if isLayoutEditsExport(skin) {
            // Editing an exported revision keeps its original source and installed identity.
            return json
        }
        json["identifier"] = skin.identifier + editedIdentifierSuffix
        json[editedSourceKey] = skin.identifier
        json[sourcePackageKey] = sourcePackageFingerprint(for: skin.fileURL)
        json["name"] = "\(skin.name) (edited)"
        return json
    }

    static func sourcePackageFingerprint(
        for url: URL,
        documentsDirectory: URL? = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    ) -> String {
        let path = url.resolvingSymlinksInPath().path

        func relativePath(in directory: URL) -> String? {
            let root = directory.resolvingSymlinksInPath().path
            let prefix = root.hasSuffix("/") ? root : root + "/"
            guard path.hasPrefix(prefix) else { return nil }
            return String(path.dropFirst(prefix.count))
        }

        let application = Bundle.main.bundleIdentifier ?? Bundle.main.bundleURL.lastPathComponent
        let key: String
        if let documentsDirectory, let relative = relativePath(in: documentsDirectory) {
            key = "documents:\(application)/\(relative)"
        } else if let relative = relativePath(in: Bundle.main.bundleURL) {
            key = "bundle:\(application)/\(relative)"
        } else {
            // Do not collapse unrelated external libraries that just use the same folder names.
            key = "file:" + path
        }
        return SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func applying(
        _ document: DeltaSkinLayoutEditsDocument,
        to tree: [String: Any]
    ) -> [String: Any] {
        var patchedTree = tree
        for device in DeltaSkinDevice.allCases {
            guard let deviceTree = tree[device.rawValue] as? [String: Any] else { continue }
            let displays = deviceTree.compactMapValues { $0 as? [String: Any] }
            var patchedDevice = deviceTree
            for orientation in DeltaSkinOrientation.allCases {
                for displayType in DeltaSkinDisplayType.allCases {
                    let source = displayType.lookupChain.first {
                        displays[$0.rawValue]?[orientation.rawValue] is [String: Any]
                    }
                    guard let source,
                          var layout = displays[source.rawValue]?[orientation.rawValue] as? [String: Any],
                          let items = layout["items"] as? [[String: Any]] else { continue }

                    let key = DeltaSkinLayoutEdits.traitKey(device: device, displayType: displayType, orientation: orientation)
                    let edits = document.traits[key] ?? [:]
                    if let editedItems = apply(edits, to: items, skinIdentifier: document.skinIdentifier) {
                        layout["items"] = editedItems
                    } else {
                        // A fallback layout also needs its own node when its source is edited, to
                        // preserve the unedited geometry that was visible under the fallback trait.
                        guard source != displayType else { continue }
                        let sourceKey = DeltaSkinLayoutEdits.traitKey(device: device, displayType: source, orientation: orientation)
                        guard let sourceEdits = document.traits[sourceKey],
                              apply(sourceEdits, to: items, skinIdentifier: document.skinIdentifier) != nil else { continue }
                    }
                    var display = patchedDevice[displayType.rawValue] as? [String: Any] ?? [:]
                    display[orientation.rawValue] = layout
                    patchedDevice[displayType.rawValue] = display
                }
            }
            patchedTree[device.rawValue] = patchedDevice
        }
        return patchedTree
    }

    private static func apply(
        _ edits: [String: DeltaSkinButtonEdit],
        to items: [[String: Any]],
        skinIdentifier: String
    ) -> [[String: Any]]? {
        guard !edits.isEmpty else { return nil }
        var editedItems = items
        var changed = false
        for (index, item) in items.enumerated() {
            // Classic skin controls use the skin identifier and raw item index (see DeltaSkin.buttons).
            guard let edit = edits["\(skinIdentifier)-button-\(index)"], !edit.isIdentity,
                  let frameValue = item["frame"] else { continue }

            if var frame = frameValue as? [String: Any],
               let x = frame["x"] as? Double, let y = frame["y"] as? Double,
               let width = frame["width"] as? Double, let height = frame["height"] as? Double {
                let edited = edit.applying(to: CGRect(x: x, y: y, width: width, height: height))
                frame["x"] = edited.minX
                frame["y"] = edited.minY
                frame["width"] = edited.width
                frame["height"] = edited.height
                editedItems[index]["frame"] = frame
                changed = true
            } else if let frame = frameValue as? [Double], frame.count == 4 {
                let edited = edit.applying(to: CGRect(x: frame[0], y: frame[1], width: frame[2], height: frame[3]))
                editedItems[index]["frame"] = [edited.minX, edited.minY, edited.width, edited.height]
                changed = true
            }
        }
        return changed ? editedItems : nil
    }

    private static func archiveFilename(for skin: any DeltaSkinProtocol, json: [String: Any]) -> String {
        if isLayoutEditsExport(skin) {
            let existingName = DeltaSkinManager.importedSourceName(for: skin.fileURL) ?? skin.fileURL.lastPathComponent
            let file = URL(fileURLWithPath: existingName)
            if file.lastPathComponent == existingName,
               DeltaSkinManager.Configuration.defaultSkinExtensions.contains(file.pathExtension.lowercased()) {
                return existingName
            }
        }

        let source = json[editedSourceKey] as? String ?? "skin"
        let fingerprint = json[sourcePackageKey] as? String ?? ""
        let filenameCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        let label = source.unicodeScalars.prefix(64).map { filenameCharacters.contains($0) ? String($0) : "-" }.joined()
        return "skin-\(label)-edited-\(fingerprint.prefix(24)).deltaskin"
    }

    private static func writeArchive(from skin: any DeltaSkinProtocol, with json: [String: Any]) throws -> URL {
        guard let jsonData = try? JSONSerialization.data(
            withJSONObject: json,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            throw DeltaSkinExportError.invalidJSON
        }

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("DeltaSkinExport-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: false)
        let outputURL = tempDir.appendingPathComponent(archiveFilename(for: skin, json: json))
        let sourceURL = skin.fileURL
        let isDirectory = (try? sourceURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

        do {
            if isDirectory {
                try exportFromDirectory(
                    sourceDir: sourceURL, jsonData: jsonData, outputURL: outputURL, fm: fm
                )
            } else {
                try exportFromArchive(
                    archiveURL: sourceURL, jsonData: jsonData, outputURL: outputURL, fm: fm
                )
            }
        } catch {
            try? fm.removeItem(at: tempDir)
            throw error
        }

        ILOG("DeltaSkinExporter: exported to \(outputURL.lastPathComponent)")
        return outputURL
    }

    /// Patch the `items` array inside `json` for the given traits.
    private static func patchItems(
        _ json: inout [String: Any],
        traits: DeltaSkinTraits,
        modifiedFrames: [Int: CGRect]
    ) throws {
        guard var representations = json["representations"] as? [String: Any] else {
            throw DeltaSkinExportError.noItemsFound(
                device: traits.device.rawValue,
                displayType: traits.displayType.rawValue,
                orientation: traits.orientation.rawValue
            )
        }

        // Navigate into the right slot, trying edgeToEdge ↔ standard fallback
        // (mirrors the fallback logic in DeltaSkin.resolveOrientationReps).
        let displayKeys = traits.displayType.lookupChain.map(\.rawValue)

        for deviceKey in deviceKeys(for: traits) {
            guard var deviceReps = representations[deviceKey] as? [String: Any] else { continue }
            for displayKey in displayKeys {
                guard var displayReps = deviceReps[displayKey] as? [String: Any] else { continue }
                guard var orientationRep = displayReps[traits.orientation.rawValue] as? [String: Any] else { continue }
                guard var items = orientationRep["items"] as? [[String: Any]] else {
                    throw DeltaSkinExportError.noItemsFound(
                        device: deviceKey,
                        displayType: displayKey,
                        orientation: traits.orientation.rawValue
                    )
                }

                // Apply frame overrides
                for (index, newFrame) in modifiedFrames {
                    guard index < items.count else { continue }
                    items[index]["frame"] = [
                        "x": newFrame.minX,
                        "y": newFrame.minY,
                        "width": newFrame.width,
                        "height": newFrame.height
                    ]
                }

                // Write back up the chain
                orientationRep["items"] = items
                displayReps[traits.orientation.rawValue] = orientationRep
                deviceReps[displayKey] = displayReps
                representations[deviceKey] = deviceReps
                json["representations"] = representations
                return  // success
            }
        }

        throw DeltaSkinExportError.noItemsFound(
            device: traits.device.rawValue,
            displayType: traits.displayType.rawValue,
            orientation: traits.orientation.rawValue
        )
    }

    /// Candidate device keys to try, primary first.
    private static func deviceKeys(for traits: DeltaSkinTraits) -> [String] {
        [traits.device.rawValue]
    }

    /// Export a directory-based skin (unzipped .deltaskin folder).
    private static func exportFromDirectory(
        sourceDir: URL,
        jsonData: Data,
        outputURL: URL,
        fm: FileManager
    ) throws {
        let tempSkinDir = fm.temporaryDirectory
            .appendingPathComponent("DeltaSkinEditorTemp-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempSkinDir) }

        try fm.copyItem(at: sourceDir, to: tempSkinDir)
        let infoURL = tempSkinDir.appendingPathComponent("info.json")
        try jsonData.write(to: infoURL)

        // shouldKeepParent: false so info.json is at the archive root (not under the temp folder name)
        do {
            try fm.zipItem(at: tempSkinDir, to: outputURL, shouldKeepParent: false)
        } catch {
            ELOG("DeltaSkinExporter: failed to zip directory to \(outputURL.lastPathComponent): \(error)")
            throw DeltaSkinExportError.archiveCreationFailed(underlying: error)
        }
    }

    /// Export a zip-archive-based .deltaskin file.
    private static func exportFromArchive(
        archiveURL: URL,
        jsonData: Data,
        outputURL: URL,
        fm: FileManager
    ) throws {
        let tempExtractDir = fm.temporaryDirectory
            .appendingPathComponent("DeltaSkinEditorExtract-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempExtractDir) }

        // Unzip original skin
        do {
            try fm.unzipItem(at: archiveURL, to: tempExtractDir)
        } catch {
            ELOG("DeltaSkinExporter: failed to unzip \(archiveURL.lastPathComponent): \(error)")
            throw DeltaSkinExportError.unzipFailed(underlying: error)
        }

        // Overwrite info.json with patched version
        let infoURL = tempExtractDir.appendingPathComponent("info.json")
        try jsonData.write(to: infoURL)

        // Rezip — shouldKeepParent: false so info.json is at the archive root
        do {
            try fm.zipItem(at: tempExtractDir, to: outputURL, shouldKeepParent: false)
        } catch {
            ELOG("DeltaSkinExporter: failed to zip to \(outputURL.lastPathComponent): \(error)")
            throw DeltaSkinExportError.archiveCreationFailed(underlying: error)
        }
    }
}
