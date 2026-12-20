//
//  SkinSystemOverrideRegistry.swift
//  SkinKitManager (moved from Provenance's PVUIBase)
//
//  Holds authoritative system mappings for installed skins, sourced from
//  catalog metadata sidecars (`<stem>.skinmeta`) written at install time and
//  from the cached remote catalog.  This lets the UI correctly group skins
//  whose `info.json` `gameTypeIdentifier` is misconfigured by the author
//  (for example a SEGA SG-1000 skin whose `info.json` accidentally declares
//  the GBA game type).
//

import Foundation
import SkinCatalogKit
import SkinKitCore

// MARK: - Sidecar Codable Payload

/// On-disk representation of a `<stem>.skinmeta` JSON file.
///
/// Stored alongside the matching `.deltaskin` / `.manicskin` package under
/// `Documents/DeltaSkins/` so that catalog-derived metadata survives across
/// launches and is replicated by the CloudKit and iCloud Drive non-database
/// syncers (see `DeltaSkinSyncSupport.allowedExtensions`).
public struct SkinCatalogSidecar: Codable, Sendable, Equatable {
    /// Version 2 added the family fields. A version 1 sidecar predates them and is migrated on read
    /// (`SkinSystemOverrideRegistry.familyMemberships(for:catalog:)`).
    public static let currentVersion = 2

    /// Sidecar schema version; bump if the file layout changes.
    public let version: Int
    /// Catalog entry id used to install this skin.
    public let catalogEntryId: String?
    /// The skin's internal identifier from `info.json`, captured at install time.
    public let skinIdentifier: String?
    /// Display name from the catalog entry.
    public let name: String?
    /// Catalog system short codes (lowercase, e.g. `["sg1000"]`).
    public let systems: [String]
    /// Optional original game-type identifier URN from the catalog entry.
    public let gameTypeIdentifier: String?
    /// The catalog entry's variant family (`groupId`), or `nil` when it has none. Version 2.
    public let groupId: String?
    /// The entry's position in its family. Version 2.
    public let groupOrder: Int?
    /// The entry's resolved variant label ("Doom"). Version 2.
    public let variantLabel: String?

    public init(
        version: Int = SkinCatalogSidecar.currentVersion,
        catalogEntryId: String?,
        skinIdentifier: String?,
        name: String?,
        systems: [String],
        gameTypeIdentifier: String?,
        groupId: String? = nil,
        groupOrder: Int? = nil,
        variantLabel: String? = nil
    ) {
        self.version = version
        self.catalogEntryId = catalogEntryId
        self.skinIdentifier = skinIdentifier
        self.name = name
        self.systems = systems
        self.gameTypeIdentifier = gameTypeIdentifier
        self.groupId = groupId
        self.groupOrder = groupOrder
        self.variantLabel = variantLabel
    }

    /// Whether the family fields are authoritative (written by a version 2 install or migration).
    public var hasFamilyFields: Bool { version >= 2 }

    /// The family fields, or `nil` for a version 1 sidecar that has not been migrated yet.
    public var familyMembership: SkinFamilyMembership? {
        guard hasFamilyFields else { return nil }
        return SkinFamilyMembership(groupId: groupId, groupOrder: groupOrder, variantLabel: variantLabel)
    }

    /// This sidecar at the current version with `membership`'s family fields.
    public func with(_ membership: SkinFamilyMembership) -> SkinCatalogSidecar {
        SkinCatalogSidecar(
            catalogEntryId: catalogEntryId,
            skinIdentifier: skinIdentifier,
            name: name,
            systems: systems,
            gameTypeIdentifier: gameTypeIdentifier,
            groupId: membership.groupId,
            groupOrder: membership.groupOrder,
            variantLabel: membership.variantLabel
        )
    }

    /// A version 1 sidecar migrated against `catalog`: the family fields of the entry whose id is
    /// `catalogEntryId`, or standalone when the catalog has no such entry. `nil` when there is
    /// nothing to migrate (already version 2) or nothing to match by (no `catalogEntryId`).
    public func migrated(using catalog: SkinCatalog, index: SkinFamilyIndex? = nil) -> SkinCatalogSidecar? {
        guard !hasFamilyFields, let catalogEntryId else { return nil }
        guard let entry = catalog.skins.first(where: { $0.id == catalogEntryId }) else {
            return with(.standalone)
        }
        return with(SkinFamilyMembership(entry: entry, index: index ?? catalog.familyIndex))
    }
}

// MARK: - Registry Actor

/// Actor that resolves the authoritative set of catalog system codes for an
/// installed skin.  Lookups are layered:
///
/// 1. In-memory cache populated when the registry first sees a skin or when
///    callers explicitly register a sidecar.
/// 2. `<stem>.skinmeta` sidecar JSON next to the skin package on disk.
/// 3. The catalog from `catalogProvider` (the cached `SkinCatalogService` catalog for
///    ``shared``), matched via the shared
///    ``matchingInstalledSkin(for:in:)`` helper so the same logic that powers
///    the catalog browser drives the override fallback.
///
/// Returning an empty set means "no override available" — callers should fall
/// back to the skin's declared `gameType` / `skinLayoutGroup`.
public actor SkinSystemOverrideRegistry {

    // MARK: - Singleton

    /// Where the registry looks for a catalog entry when a skin has no sidecar. Returns `nil` when
    /// no catalog is available.
    public typealias CatalogProvider = @Sendable () async -> SkinCatalog?

    /// The shared registry. Its catalog fallback is the cached `SkinCatalogService.shared` catalog
    /// (memory, then disk, then the network when stale), which is what Provenance's registry read.
    public static let shared = SkinSystemOverrideRegistry(catalogProvider: SkinSystemOverrideRegistry.sharedServiceCatalog)

    /// `SkinCatalogService.shared`'s catalog, or `nil` when it can't be loaded.
    public static let sharedServiceCatalog: CatalogProvider = {
        do {
            return try await SkinCatalogService.shared.catalog(forceRefresh: false)
        } catch {
            DLOG("SkinSystemOverrideRegistry: Catalog unavailable for override fallback: \(error)")
            return nil
        }
    }

    /// A provider with no catalog: only sidecars and registered overrides count.
    public static let noCatalog: CatalogProvider = { nil }

    private let catalogProvider: CatalogProvider
    private nonisolated let sidecarLock = NSLock()

    nonisolated func withSidecarAccess<Result>(_ body: () throws -> Result) rethrows -> Result {
        try sidecarLock.withLock(body)
    }

    nonisolated static func clearCatalogLinks() {
        catalogLinks.clear()
    }

    nonisolated static func prepareCatalogLinks(for skins: [any DeltaSkinProtocol]) {
        catalogLinks.clear()
        var directoryIndexes: [URL: SidecarSiblingIndex] = [:]
        for skin in skins {
            let directory = skin.fileURL.deletingLastPathComponent().standardizedFileURL
            let siblings = directoryIndexes[directory] ?? SidecarSiblingIndex(directory: directory)
            directoryIndexes[directory] = siblings
            _ = catalogLinks.entryId(for: skin, siblings: siblings.siblings(of: skin.fileURL))
        }
    }

    private static let catalogLinks = CatalogSidecarLinkCache()

    nonisolated static func catalogEntryId(for skin: any DeltaSkinProtocol) -> String? {
        catalogLinks.entryId(for: skin)
    }

    /// Public initializer so tests and tooling can spin up a fresh registry
    /// without polluting the singleton's caches.
    ///
    /// - Parameter catalogProvider: the fallback consulted when a skin has no sidecar. The default
    ///   is `noCatalog`, so a fresh registry never touches the network.
    public init(catalogProvider: @escaping CatalogProvider = SkinSystemOverrideRegistry.noCatalog) {
        self.catalogProvider = catalogProvider
    }

    // MARK: - Caches

    /// Installed package path to override codes.
    ///
    /// Path is the key because installed skins can share or omit an identifier.
    private var overridesByPath: [String: Set<String>] = [:]

    /// The fallback catalog indexed for matching, kept until a different catalog arrives.
    private var catalogMatchIndex: CatalogMatchIndex?

    // MARK: - File Naming

    /// Sidecar files are stored next to the skin package and share its stem
    /// (e.g. `cool-skin.deltaskin` → `cool-skin.skinmeta`).
    public static let sidecarPathExtension = "skinmeta"

    /// Returns the sidecar URL to write. Same-stem packages use their full filenames.
    public nonisolated static func sidecarURL(for skinFileURL: URL) -> URL {
        let exact = exactSidecarURL(for: skinFileURL)
        if FileManager.default.fileExists(atPath: exact.path) || !sameStemSiblings(of: skinFileURL).isEmpty {
            return exact
        }
        return legacySidecarURL(for: skinFileURL)
    }

    private nonisolated static func exactSidecarURL(for skinFileURL: URL) -> URL {
        skinFileURL.appendingPathExtension(sidecarPathExtension)
    }

    private nonisolated static func legacySidecarURL(for skinFileURL: URL) -> URL {
        skinFileURL.deletingPathExtension().appendingPathExtension(sidecarPathExtension)
    }

    private nonisolated static func sameStemSiblings(of skinFileURL: URL) -> [URL] {
        SidecarSiblingIndex(directory: skinFileURL.deletingLastPathComponent()).siblings(of: skinFileURL)
    }

    /// A directory listing reused while a manager warms links for all its scanned packages.
    struct SidecarSiblingIndex {
        let caseSensitive: Bool
        let byStem: [String: [URL]]

        init(directory: URL, contents: [URL]? = nil) {
            let volume = try? directory.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
            let caseSensitive = volume?.volumeSupportsCaseSensitiveNames ?? true
            let packages = contents ?? (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            )) ?? []
            self.caseSensitive = caseSensitive
            let possiblePackages = packages.filter {
                !$0.pathExtension.isEmpty && $0.pathExtension.lowercased() != SkinSystemOverrideRegistry.sidecarPathExtension
            }
            self.byStem = Dictionary(grouping: possiblePackages) { Self.stem(of: $0, caseSensitive: caseSensitive) }
        }

        func siblings(of package: URL) -> [URL] {
            let stem = Self.stem(of: package, caseSensitive: caseSensitive)
            return (byStem[stem] ?? []).filter { sibling in
                guard !DeltaSkinManager.importNamesMatch(sibling.lastPathComponent, package.lastPathComponent,
                                                        caseSensitive: caseSensitive) else { return false }
                // A standalone registry has no manager configuration. Recognize custom package
                // extensions by their contents, and only open peers that share the requested stem.
                let standard = DeltaSkinManager.Configuration.defaultSkinExtensions.union(["zip"])
                return standard.contains(sibling.pathExtension.lowercased()) || (try? DeltaSkin(fileURL: sibling)) != nil
            }
        }

        private static func stem(of package: URL, caseSensitive: Bool) -> String {
            let name = package.deletingPathExtension().lastPathComponent
            return caseSensitive ? name : name.folding(options: .caseInsensitive, locale: nil)
        }
    }

    /// Preserves an existing owner before a new same-stem package can make a legacy note ambiguous.
    /// The caller holds the sidecar lock and rolls the move back if the package install fails.
    nonisolated func migrateLegacySidecarBeforeAddingSibling(at package: URL) throws -> (legacy: URL, exact: URL)? {
        let legacyURL = Self.legacySidecarURL(for: package)
        guard let legacy = decodeSidecar(at: legacyURL) else { return nil }
        let owners = Self.sameStemSiblings(of: package).filter { sibling in
            guard !FileManager.default.fileExists(atPath: Self.exactSidecarURL(for: sibling).path),
                  let skin = try? DeltaSkin(fileURL: sibling) else { return false }
            return legacy.skinIdentifier == nil || legacy.skinIdentifier == skin.identifier
        }
        guard owners.count == 1, let owner = owners.first else { return nil }
        let exact = Self.exactSidecarURL(for: owner)
        try FileManager.default.moveItem(at: legacyURL, to: exact)
        return (legacyURL, exact)
    }

    nonisolated func sidecarURLsForRemoval(for skinFileURL: URL) -> [URL] {
        let exact = Self.exactSidecarURL(for: skinFileURL)
        let legacyURL = Self.legacySidecarURL(for: skinFileURL)
        let siblings = Self.sameStemSiblings(of: skinFileURL)
        guard !siblings.isEmpty else { return [exact, legacyURL] }
        guard let legacy = decodeSidecar(at: legacyURL),
              let installed = try? DeltaSkin(fileURL: skinFileURL),
              legacy.skinIdentifier == nil || legacy.skinIdentifier == installed.identifier,
              !Self.legacyNoteCanBelongToSibling(legacy, siblings: siblings) else { return [exact] }
        return [exact, legacyURL]
    }

    private nonisolated static func legacyNoteCanBelongToSibling(
        _ legacy: SkinCatalogSidecar, siblings: [URL]
    ) -> Bool {
        siblings.contains { sibling in
            guard !FileManager.default.fileExists(atPath: exactSidecarURL(for: sibling).path) else { return false }
            guard let owner = legacy.skinIdentifier, let skin = try? DeltaSkin(fileURL: sibling) else { return true }
            return skin.identifier == owner
        }
    }

    // MARK: - Public API

    /// Returns the catalog system codes that should be used for `skin`, if any.
    ///
    /// Codes are lowercased to align with Provenance's `SystemIdentifier.skinCatalogSystemCode`.
    public func systemCodes(for skin: any DeltaSkinProtocol) async -> Set<String> {
        if let codes = storedCodes(for: skin) {
            return codes
        }
        guard let catalog = await catalogProvider() else { return [] }
        return catalogDerivedCodes(for: skin, in: matchIndex(for: catalog))
    }

    /// Batch lookup that maps each skin's identifier to its override codes
    /// (omitting skins with no override).  Avoids per-skin actor hops in tight
    /// filter loops like `DeltaSkinManager.skins(for:)`.
    ///
    /// The catalog is asked for once when a skin has no usable cached or sidecar systems.
    public func overrideCodesByIdentifier(for skins: [any DeltaSkinProtocol]) async -> [String: Set<String>] {
        var result: [String: Set<String>] = [:]
        var withoutStoredCodes: [any DeltaSkinProtocol] = []
        for skin in skins {
            if let codes = storedCodes(for: skin) {
                result[skin.identifier] = codes
            } else {
                withoutStoredCodes.append(skin)
            }
        }
        guard !withoutStoredCodes.isEmpty, let catalog = await catalogProvider() else { return result }
        let index = matchIndex(for: catalog)
        for skin in withoutStoredCodes {
            let codes = catalogDerivedCodes(for: skin, in: index)
            if !codes.isEmpty {
                result[skin.identifier] = codes
            }
        }
        return result
    }

    /// The codes already known for `skin` without a catalog: the in-memory cache, then its sidecar.
    /// `nil` when neither has any.
    private func storedCodes(for skin: any DeltaSkinProtocol) -> Set<String>? {
        let pathKey = Self.pathKey(for: skin.fileURL)
        if let cached = overridesByPath[pathKey], !cached.isEmpty {
            return cached
        }
        if let sidecar = readSidecar(for: skin.fileURL, skinIdentifier: skin.identifier) {
            let codes = Self.normalize(sidecar.systems)
            if !codes.isEmpty {
                overridesByPath[pathKey] = codes
                return codes
            }
        }
        return nil
    }

    /// Persist a sidecar for a freshly installed skin and warm the in-memory cache.
    ///
    /// - Parameter index: the whole catalog's family index, so the stored variant label falls back
    ///   the same way the store showed it. Without one only the entry's own `variantLabel` and
    ///   " — " suffix count.
    public func writeSidecar(
        for skinFileURL: URL,
        entry: SkinCatalogEntry,
        skinIdentifier: String?,
        index: SkinFamilyIndex? = nil
    ) async throws {
        let codes = try persistSidecar(for: skinFileURL, entry: entry, skinIdentifier: skinIdentifier, index: index)
        overridesByPath[Self.pathKey(for: skinFileURL)] = codes
    }

    @discardableResult
    nonisolated func persistSidecar(
        for skinFileURL: URL,
        entry: SkinCatalogEntry,
        skinIdentifier: String?,
        index: SkinFamilyIndex?
    ) throws -> Set<String> {
        let membership = SkinFamilyMembership(entry: entry, index: index)
        let sidecar = SkinCatalogSidecar(
            catalogEntryId: entry.id,
            skinIdentifier: skinIdentifier,
            name: entry.name,
            systems: Array(Self.normalize(entry.systems)).sorted(),
            gameTypeIdentifier: entry.gameTypeIdentifier,
            groupId: membership.groupId,
            groupOrder: membership.groupOrder,
            variantLabel: membership.variantLabel
        )
        try withSidecarAccess {
            try writeSidecar(sidecar, to: Self.sidecarURL(for: skinFileURL))
        }
        Self.clearCatalogLinks()

        return Set(sidecar.systems)
    }

    /// Each skin's variant-family membership, keyed by skin identifier, for grouping a picker.
    /// Standalone skins are omitted.
    ///
    /// Reads each skin's sidecar. A version 1 sidecar (installed before families) is migrated on
    /// read: matched by `catalogEntryId` against `catalog` and rewritten at version 2, standalone
    /// when the catalog has no such entry. With no catalog it stays unmigrated and is retried next
    /// time. Skins without a sidecar (imported by hand, bundled) are standalone.
    ///
    /// - Parameter catalog: pass a catalog that is already in memory
    ///   (`SkinCatalogService.cachedCatalog()`); this never fetches one.
    public func familyMemberships(
        for skins: [any DeltaSkinProtocol],
        catalog: SkinCatalog?
    ) async -> [String: SkinFamilyMembership] {
        var result: [String: SkinFamilyMembership] = [:]
        var index: SkinFamilyIndex?
        for skin in skins {
            guard let sidecar = readSidecar(for: skin.fileURL, skinIdentifier: skin.identifier) else { continue }
            if let membership = sidecar.familyMembership {
                if !membership.isStandalone {
                    result[skin.identifier] = membership
                }
                continue
            }
            guard let catalog else { continue }
            if index == nil {
                index = catalog.familyIndex
            }
            let current = withSidecarAccess { () -> SkinCatalogSidecar? in
                guard let current = readSidecar(for: skin.fileURL, skinIdentifier: skin.identifier) else { return nil }
                guard let migrated = current.migrated(using: catalog, index: index) else { return current }
                do {
                    try writeSidecar(migrated, to: Self.sidecarURL(for: skin.fileURL))
                } catch {
                    WLOG("SkinSystemOverrideRegistry: Could not migrate sidecar for '\(skin.name)': \(error)")
                }
                return migrated
            }
            if let membership = current?.familyMembership, !membership.isStandalone {
                result[skin.identifier] = membership
            }
        }
        return result
    }

    /// Removes the sidecar (if present) and forgets any in-memory overrides
    /// associated with the skin.  Safe to call even when no sidecar exists.
    public func removeSidecar(for skinFileURL: URL, skinIdentifier _: String?) async {
        withSidecarAccess {
            for url in sidecarURLsForRemoval(for: skinFileURL) {
                try? FileManager.default.removeItem(at: url)
            }
        }
        Self.clearCatalogLinks()
        forgetOverrides(for: skinFileURL)
    }

    func forgetOverrides(for skinFileURL: URL) {
        overridesByPath.removeValue(forKey: Self.pathKey(for: skinFileURL))
    }

    private static func pathKey(for url: URL) -> String {
        // Resolve aliases in the parent even after the package itself has been removed.
        url.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(url.lastPathComponent).standardizedFileURL.path
    }

    /// Drops every cached override.  Tests and tooling use this to start fresh.
    public func reset() async {
        overridesByPath.removeAll()
    }

    // MARK: - Sidecar IO

    /// Reads and decodes a sidecar JSON file if it exists for the given skin.
    /// Errors are swallowed (and logged) since a malformed sidecar should not
    /// prevent the rest of the skin system from functioning.
    nonisolated public func readSidecar(for skinFileURL: URL) -> SkinCatalogSidecar? {
        readSidecar(for: skinFileURL, skinIdentifier: nil)
    }

    nonisolated func readSidecar(
        for skinFileURL: URL, skinIdentifier: String?, knownSiblings: [URL]? = nil
    ) -> SkinCatalogSidecar? {
        let exact = Self.exactSidecarURL(for: skinFileURL)
        let hasExact = FileManager.default.fileExists(atPath: exact.path)
        let note = hasExact ? exact : Self.legacySidecarURL(for: skinFileURL)
        guard let sidecar = decodeSidecar(at: note) else { return nil }
        if let owner = sidecar.skinIdentifier,
           let actual = skinIdentifier ?? (try? DeltaSkin(fileURL: skinFileURL))?.identifier,
           owner != actual { return nil }
        if !hasExact {
            // A legacy note can identify an unqualified package only if no sibling can own it.
            let siblings = knownSiblings ?? Self.sameStemSiblings(of: skinFileURL)
            guard !Self.legacyNoteCanBelongToSibling(sidecar, siblings: siblings) else { return nil }
        }
        return sidecar
    }

    private nonisolated func decodeSidecar(at url: URL) -> SkinCatalogSidecar? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(SkinCatalogSidecar.self, from: data)
        } catch {
            WLOG("SkinSystemOverrideRegistry: Failed to read sidecar at \(url.path): \(error)")
            return nil
        }
    }

    /// Writes the sidecar atomically, creating intermediate directories if needed.
    private nonisolated func writeSidecar(_ sidecar: SkinCatalogSidecar, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(sidecar)
        try data.write(to: url, options: [.atomic])
    }

    // MARK: - Catalog Fallback

    /// The index for `catalog`, rebuilt only when the catalog's entries differ from the indexed ones.
    private func matchIndex(for catalog: SkinCatalog) -> CatalogMatchIndex {
        let signature = CatalogMatchIndex.signature(of: catalog)
        if let index = catalogMatchIndex, index.signature == signature {
            return index
        }
        let index = CatalogMatchIndex(catalog: catalog, signature: signature)
        catalogMatchIndex = index
        return index
    }

    /// The normalized `systems` of the catalog entry that matches `skin`, cached when there are any.
    /// Empty when no entry matches or the entry lists no usable system.
    private func catalogDerivedCodes(for skin: any DeltaSkinProtocol, in index: CatalogMatchIndex) -> Set<String> {
        let linkedEntryId = readSidecar(for: skin.fileURL, skinIdentifier: skin.identifier)?.catalogEntryId
        guard let systems = index.systems(matching: skin, linkedEntryId: linkedEntryId) else { return [] }
        let codes = Self.normalize(systems)
        if !codes.isEmpty {
            overridesByPath[Self.pathKey(for: skin.fileURL)] = codes
        }
        return codes
    }

    // MARK: - Helpers

    private static func normalize(_ codes: [String]) -> Set<String> {
        Set(
            codes
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty && !SkinStorePolicy.defaultPlaceholderSystemCodes.contains($0) }
        )
    }
}

// MARK: - Catalog index

/// A catalog's entries keyed the four ways ``matchingInstalledSkin(for:in:)`` matches one, so looking
/// a skin up is four dictionary reads.
///
/// The registry used to run that function once per catalog entry for every skin without a sidecar:
/// with 145 installed skins and a 1,400-entry catalog a skin picker spent ten seconds on "Loading
/// skins", and did so again each time it opened because a miss was never remembered.
struct CatalogMatchIndex {
    /// Identifies the entries the index was built from.
    let signature: Int

    private let systemsByEntry: [[String]]
    private let entryByIdentifier: [String: Int]
    private let entryByPreferredStem: [String: Int]
    private let entryByDownloadStem: [String: Int]
    private let entryByName: [String: Int]

    /// Changes whenever an entry is added, removed, reordered, or changes a field matching reads.
    static func signature(of catalog: SkinCatalog) -> Int {
        var hasher = Hasher()
        hasher.combine(catalog.skins.count)
        for entry in catalog.skins {
            hasher.combine(entry.id)
            hasher.combine(entry.name)
            hasher.combine(entry.downloadURL)
            hasher.combine(entry.systems)
        }
        return hasher.finalize()
    }

    init(catalog: SkinCatalog, signature: Int) {
        self.signature = signature
        var systemsByEntry: [[String]] = []
        var byIdentifier: [String: Int] = [:]
        var byPreferredStem: [String: Int] = [:]
        var byDownloadStem: [String: Int] = [:]
        var byName: [String: Int] = [:]
        systemsByEntry.reserveCapacity(catalog.skins.count)
        for (position, entry) in catalog.skins.enumerated() {
            systemsByEntry.append(entry.systems)
            // The earliest entry keeps each key, as the entry-by-entry search found the earliest match.
            byIdentifier[entry.id] = byIdentifier[entry.id] ?? position
            let preferredStem = entry.preferredLocalDownloadStem
            if !preferredStem.isEmpty {
                byPreferredStem[preferredStem] = byPreferredStem[preferredStem] ?? position
            }
            let downloadStem = Self.stem(of: entry.downloadURL)
            if !downloadStem.isEmpty {
                byDownloadStem[downloadStem] = byDownloadStem[downloadStem] ?? position
            }
            let name = entry.name.lowercased()
            byName[name] = byName[name] ?? position
        }
        self.systemsByEntry = systemsByEntry
        entryByIdentifier = byIdentifier
        entryByPreferredStem = byPreferredStem
        entryByDownloadStem = byDownloadStem
        entryByName = byName
    }

    /// A linked package uses only its catalog entry. Without a link, use the first
    /// match by identifier, preferred or download stem, or name.
    func systems(matching skin: any DeltaSkinProtocol, linkedEntryId: String? = nil) -> [String]? {
        if let linkedEntryId {
            return entryByIdentifier[linkedEntryId].map { systemsByEntry[$0] }
        }
        let stem = Self.stem(of: skin.fileURL)
        let position = [
            entryByIdentifier[skin.identifier],
            entryByPreferredStem[stem],
            entryByDownloadStem[stem],
            entryByName[skin.name.lowercased()]
        ].compactMap { $0 }.min()
        return position.map { systemsByEntry[$0] }
    }

    private static func stem(of url: URL) -> String {
        url.deletingPathExtension().lastPathComponent.lowercased()
    }
}

// MARK: - Matching a catalog entry to an installed skin

/// Memoize sidecar identity during catalog rendering, where the same installed skins
/// are compared with many entries. Sidecar writes and scans drop the memoized results.
private final class CatalogSidecarLinkCache: @unchecked Sendable {
    private struct Key: Hashable {
        let url: URL
        let identifier: String
    }

    private let lock = NSLock()
    private var entryIds: [Key: String] = [:]
    private var revision: UInt64 = 0

    func entryId(for skin: any DeltaSkinProtocol, siblings: [URL]? = nil) -> String? {
        let url = skin.fileURL.standardizedFileURL
        let key = Key(url: url, identifier: skin.identifier)
        let (cached, observedRevision) = lock.withLock { (entryIds[key], revision) }
        if let cached { return cached.isEmpty ? nil : cached }

        let sidecar = SkinSystemOverrideRegistry.shared.readSidecar(
            for: url, skinIdentifier: skin.identifier, knownSiblings: siblings
        )
        let entryId: String?
        if let sidecar, sidecar.skinIdentifier == nil || sidecar.skinIdentifier == skin.identifier {
            entryId = sidecar.catalogEntryId
        } else {
            entryId = nil
        }

        lock.withLock {
            // A sidecar may have changed while this read was in progress.
            if observedRevision == revision { entryIds[key] = entryId ?? "" }
        }
        return entryId
    }

    func clear() {
        lock.withLock {
            revision &+= 1
            entryIds.removeAll()
        }
    }
}

/// Membership-only counterpart of matchingInstalledSkin. Resolve sidecars once
/// per installed skin, not once per pair of catalog and installed skins.
struct InstalledSkinIndex {
    private var ids = Set<String>()
    private var stems = Set<String>()
    private var names = Set<String>()

    init(_ skins: [any DeltaSkinProtocol]) {
        for skin in skins {
            if let linked = SkinSystemOverrideRegistry.catalogEntryId(for: skin) {
                ids.insert(linked)
                continue
            }
            ids.insert(skin.identifier)
            let stem = skin.fileURL.deletingPathExtension().lastPathComponent.lowercased()
            if !stem.isEmpty { stems.insert(stem) }
            names.insert(skin.name.lowercased())
        }
    }

    func contains(_ entry: SkinCatalogEntry) -> Bool {
        ids.contains(entry.id) || stems.contains(entry.preferredLocalDownloadStem)
            || stems.contains(entry.downloadURL.deletingPathExtension().lastPathComponent.lowercased())
            || names.contains(entry.name.lowercased())
    }
}

/// Finds the first locally installed skin that matches a catalog entry.
///
/// Matching is done in priority order:
/// 1. The installed package's sidecar identifies the catalog entry.
/// 2. Catalog `id` matches the skin's internal `identifier` (exact match).
/// 3. The on-disk stem matches ``SkinCatalogEntry/preferredLocalDownloadFileName()``.
/// 4. The download URL filename (without extension) matches the skin's file on disk.
/// 5. The catalog `name` matches the skin's `name` (case-insensitive).
///
/// Moved from Provenance's `SkinCatalogBrowserView.swift`, where the browser and the detail view
/// shared it. The registry checks sidecar metadata before applying the four fallback rules in
/// ``CatalogMatchIndex``.
public func matchingInstalledSkin(for entry: SkinCatalogEntry, in skins: [any DeltaSkinProtocol]) -> (any DeltaSkinProtocol)? {
    guard !skins.isEmpty else { return nil }

    var unlinked: [any DeltaSkinProtocol] = []
    for skin in skins {
        if let catalogEntryId = SkinSystemOverrideRegistry.catalogEntryId(for: skin) {
            if catalogEntryId == entry.id { return skin }
        } else {
            unlinked.append(skin)
        }
    }

    if let match = unlinked.first(where: { $0.identifier == entry.id }) {
        return match
    }

    let preferredStem = entry.preferredLocalDownloadStem
    if !preferredStem.isEmpty, let match = unlinked.first(where: {
        $0.fileURL.deletingPathExtension().lastPathComponent.lowercased() == preferredStem
    }) {
        return match
    }

    let catalogStem = entry.downloadURL.deletingPathExtension().lastPathComponent.lowercased()
    if !catalogStem.isEmpty, let match = unlinked.first(where: {
        $0.fileURL.deletingPathExtension().lastPathComponent.lowercased() == catalogStem
    }) {
        return match
    }

    let entryNameLower = entry.name.lowercased()
    return unlinked.first(where: { $0.name.lowercased() == entryNameLower })
}

/// Checks whether a catalog entry matches any locally installed skin.
///
/// Delegates to `matchingInstalledSkin(for:in:)` for consistent matching logic.
public func isCatalogSkinInstalled(_ entry: SkinCatalogEntry, in skins: [any DeltaSkinProtocol]) -> Bool {
    matchingInstalledSkin(for: entry, in: skins) != nil
}

// MARK: - Import file naming

extension SkinCatalogEntry {
    /// Stable local filename for a catalog download before it is copied into ``Documents/DeltaSkins``.
    ///
    /// Always ends with `.deltaskin` so ``DeltaSkinManager`` includes the file when scanning the import folder,
    /// even when ``downloadURL`` uses a generic last path component (for example GitHub release asset URLs).
    ///
    /// This is Provenance's naming and `matchingInstalledSkin` depends on it. iFly and iCube name
    /// downloads with `SkinStorePolicy.downloadFileName(for:)`, which keeps the entry's extension.
    public func preferredLocalDownloadFileName() -> String {
        let sanitized = Self.sanitizedCatalogSkinIdForFileName(id)
        return "\(sanitized).deltaskin"
    }

    // Relative file URLs resolve the current directory (getcwd/stat) on every
    // catalog comparison. The preferred name is the sanitized ID plus a fixed extension.
    fileprivate var preferredLocalDownloadStem: String {
        Self.sanitizedCatalogSkinIdForFileName(id).lowercased()
    }

    /// Removes characters that are unsafe or misleading in a single path component.
    private static func sanitizedCatalogSkinIdForFileName(_ rawId: String) -> String {
        let trimmed = rawId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "skin" }
        let separators = CharacterSet(charactersIn: "/:\\\n\r\t")
        let collapsed = trimmed.components(separatedBy: separators).filter { !$0.isEmpty }.joined(separator: "-")
        return collapsed.isEmpty ? "skin" : collapsed
    }
}
