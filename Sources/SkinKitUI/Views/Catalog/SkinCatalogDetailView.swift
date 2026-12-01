#if canImport(UIKit)
import SkinKitCore
import SkinKitManager
import SkinCatalogKit
#if !os(tvOS)
import SkinKitRetroArch
#endif
//
//  SkinCatalogDetailView.swift
//  PVUIBase
//
//  Created for Provenance (GitHub issue #2545)
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Full-detail view for a single skin catalog entry.
///
/// Shows screenshots, metadata, and provides a "Download & Install" button
/// that downloads the `.deltaskin` file and installs it via `DeltaSkinManager`.
public struct SkinCatalogDetailView: View {

    // MARK: - Properties

    let entry: SkinCatalogEntry
    /// When set (e.g. opened from pause while playing), preferences and notifications use this system so they match ``EmulatorWithSkinView``.
    private let activationContextSystemIdentifier: DeltaSkinSystem?
    /// When set, activation writes **game** scope so per-game prefs override any prior selection (system-only writes were ignored by the effective-skin chain).
    private let activationContextGameId: String?
    /// The variant family this entry belongs to, when opened from a family card. Its members are
    /// listed with per-variant installs and "Install all".
    private let family: SkinFamily?
    /// The whole catalog's family index, so installs store the label the store showed.
    private let familyIndex: SkinFamilyIndex?
    /// The host's store, when the browser is scoped to one: installs go through its installer, and
    /// the parts that read Provenance's skin library (activation, Send to RetroArch, creator
    /// profiles) are not shown.
    private let store: SkinCatalogStoreHost?

    // MARK: - State

    @StateObject private var familyModel: SkinFamilyInstallModel

    @State private var downloadState: DownloadState = .idle
    @State private var screenshotIndex = 0
    @State private var glowIntensity: CGFloat = 0.5
    @State private var downloadTask: Task<Void, Never>?
    @State private var activationTask: Task<Void, Never>?
    @State private var activationState: ActivationState = .idle
    /// The creator directory, once fetched, so the credit opens the claimed profile.
    @State private var creatorIndex: SkinCreatorIndex?
    /// The creator whose profile sheet is open.
    @State private var profileCreator: SkinCreatorCredit?
    #if !os(tvOS)
    /// The installed skin this entry matches, when RetroArch has a button mapping for its system.
    @State private var retroArchCandidate: RetroArchSendItem?
    /// The skin whose Send to RetroArch sheet is open.
    @State private var retroArchPresented: RetroArchSendItem?
    #endif

    /// Observe the skin manager so we can detect already-installed skins.
    @ObservedObject private var skinManager = DeltaSkinManager.shared
    /// Installs in flight from any path (this button, the family's per-variant install and
    /// "Install all"), so the same entry is never downloaded and imported twice at once.
    @ObservedObject private var installTracker = SkinCatalogInstallTracker.shared

    // MARK: - Types

    private enum DownloadState: Equatable {
        case idle
        case downloading(progress: Double)
        case installing
        case installed
        case failed(String)
    }

    private enum ActivationState: Equatable {
        case idle
        case activating
        case activated
        case failed(String)
    }

    // MARK: - Init

    public init(
        entry: SkinCatalogEntry,
        family: SkinFamily? = nil,
        familyIndex: SkinFamilyIndex? = nil,
        store: SkinCatalogStoreHost? = nil,
        activationContextSystemIdentifier: DeltaSkinSystem? = nil,
        activationContextGameId: String? = nil
    ) {
        self.entry = entry
        self.family = family
        self.familyIndex = familyIndex
        self.store = store
        let modelFamily = family ?? SkinFamily(id: "entry:\(entry.id)", groupId: nil, name: entry.name, members: [entry], labels: [:])
        _familyModel = StateObject(wrappedValue: SkinFamilyInstallModel(family: modelFamily, familyIndex: familyIndex))
        self.activationContextSystemIdentifier = activationContextSystemIdentifier
        self.activationContextGameId = activationContextGameId.flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: - Body

    public var body: some View {
        ZStack {
            SkinKitTheme.current.background()
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    screenshotSection
                    metadataSection
                    descriptionSection
                    statsSection
                    installSection
                    variantsSection
                    systemTagsSection
                    if !entry.tags.isEmpty {
                        tagsSection(entry.tags)
                    }
                    sourceSection
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .skinKitBackdropColorScheme()
        .navigationTitle(Text(catalog: "Skin Details"))
        #if !os(tvOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                glowIntensity = 0.8
            }
            // Check if this skin is already installed locally so the
            // action section shows "INSTALLED" instead of "DOWNLOAD".
            // A store's installer already knows; it never scans Provenance's library.
            if store == nil { Task { await checkIfAlreadyInstalled() } }
        }
        .onChange(of: skinManager.skinsAreLoaded) { _, loaded in
            // Re-check once skins finish loading (scan may complete after
            // onAppear if it was triggered lazily).
            if loaded, store == nil { Task { await checkIfAlreadyInstalled() } }
        }
        .onChange(of: skinManager.loadedSkins.count) { _, _ in
            // Re-check after subsequent imports or rescans so the
            // installed state stays accurate even when skinsAreLoaded
            // was already true.
            if store == nil { Task { await checkIfAlreadyInstalled() } }
        }
        .onDisappear {
            downloadTask?.cancel()
            activationTask?.cancel()
        }
        .skinCreatorProfile(
            $profileCreator,
            activationContextSystemIdentifier: activationContextSystemIdentifier,
            activationContextGameId: activationContextGameId
        )
        .task {
            // Creator profiles install into Provenance's library, so a store keeps plain credits.
            guard store == nil else { return }
            creatorIndex = try? await SkinCreatorDirectory.shared.index()
            if let creatorIndex { CreatorFollowStore.shared.resolveAuthors(using: creatorIndex) }
        }
        #if !os(tvOS)
        // Offer Send to RetroArch once the skin is installed (also right after the download finishes).
        .task(id: downloadState) {
            guard store == nil, downloadState == .installed else { retroArchCandidate = nil; return }
            let skins = (try? await skinManager.availableSkins()) ?? []
            if let skin = matchingInstalledSkin(for: entry, in: skins), RetroArchSendAvailability.isSupported(skin: skin) {
                retroArchCandidate = RetroArchSendItem(skin: skin)
            } else {
                retroArchCandidate = nil
            }
        }
        .retroArchSendSheet(item: $retroArchPresented)
        #endif
    }

    // MARK: - Store or library

    /// Download & Install: the store's installer when a host scopes the browser, else Provenance's
    /// own download into `DeltaSkinManager`.
    @ViewBuilder
    private var installSection: some View {
        #if os(tvOS)
        actionSection
        #else
        if let store {
            SkinStoreDetailActionSection(entry: entry, store: store, installer: store.installer)
        } else {
            actionSection
        }
        #endif
    }

    @ViewBuilder
    private var variantsSection: some View {
        #if os(tvOS)
        familySection
        #else
        if let store {
            let shown = family ?? familyModel.family
            if shown.isMultiFile || entry.hasPackedVariants {
                SkinStoreVariantsSection(
                    family: shown,
                    current: entry,
                    store: store,
                    installer: store.installer,
                    destination: memberDestination
                )
            }
        } else {
            familySection
        }
        #endif
    }

    private func memberDestination(_ member: SkinCatalogEntry) -> AnyView {
        AnyView(SkinCatalogDetailView(
            entry: member,
            family: family,
            familyIndex: familyIndex,
            store: store,
            activationContextSystemIdentifier: activationContextSystemIdentifier,
            activationContextGameId: activationContextGameId
        ))
    }

    // MARK: - Family Section

    /// The family's variants (split files) or this file's packed variants, when there are any.
    @ViewBuilder
    private var familySection: some View {
        let shown = family ?? familyModel.family
        if shown.isMultiFile || entry.hasPackedVariants {
            SkinFamilyVariantsSection(
                family: shown,
                current: entry,
                model: familyModel,
                destination: memberDestination
            )
        }
    }

    // MARK: - Screenshot Section

    private var screenshotSection: some View {
        let screenshots: [URL] = {
            if !entry.screenshotURLs.isEmpty {
                return entry.screenshotURLs
            }
            if let thumb = entry.thumbnailURL {
                return [thumb]
            }
            return []
        }()

        return Group {
            if !screenshots.isEmpty {
                TabView(selection: $screenshotIndex) {
                    ForEach(Array(screenshots.enumerated()), id: \.offset) { index, url in
                        screenshotCell(url: url)
                            .tag(index)
                    }
                }
                #if !os(tvOS)
                .tabViewStyle(.page(indexDisplayMode: screenshots.count > 1 ? .always : .never))
                #endif
                .frame(height: 280)
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .frame(height: 1)
                        .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        .opacity(glowIntensity * 0.6),
                    alignment: .bottom
                )
            } else {
                // Placeholder when no screenshots available
                ZStack {
                    Color.black.opacity(0.4)
                    VStack(spacing: 12) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 60))
                            .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        Text(catalog: "NO PREVIEW")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                            .tracking(2)
                    }
                }
                .frame(height: 200)
            }
        }
    }

    private func screenshotCell(url: URL) -> some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .empty:
                ZStack {
                    Color.black.opacity(0.4)
                    ProgressView()
                        .tint(SkinKitTheme.current.pink)
                }
            case .success(let image):
                image
                    .resizable()
                    .scaledToFit()
            case .failure:
                ZStack {
                    Color.black.opacity(0.4)
                    Image(systemName: "photo.slash")
                        .font(.system(size: 30))
                        .foregroundColor(.white.opacity(0.3))
                }
            @unknown default:
                Color.black.opacity(0.4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Metadata Section

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.name)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                    .shadow(color: SkinKitTheme.current.pink.opacity(glowIntensity * 0.4), radius: 2)

                Spacer()

                if let version = entry.version {
                    Text("v\(version)")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "person.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.5))
                creditView
                followButton
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    /// Follow / Following for the entry's creator (follow creators spec §3), on the credit row.
    @ViewBuilder
    private var followButton: some View {
        if store == nil, let creator = (creatorIndex ?? SkinCreatorIndex.empty).creator(for: entry) {
            SkinCreatorFollowButton(slug: creator.slug, displayName: creator.displayName,
                                    unresolvedAuthor: creatorIndex == nil && entry.creatorSlug == nil ? entry.author : nil)
                .padding(.leading, 6)
        }
    }

    /// "by <author>". A button that opens the creator's profile when the entry resolves to a
    /// creator (it has an author or a `creator`); the text is unchanged either way. The profile
    /// follows the entry's `creator`, which can differ from the credited `author` (spec §6).
    @ViewBuilder
    private var creditView: some View {
        let label = Text("by \(entry.author ?? "Unknown")")
            .font(.system(size: 14))
            .foregroundColor(.white.opacity(0.7))
        if store == nil, let creator = (creatorIndex ?? SkinCreatorIndex.empty).creator(for: entry) {
            Button {
                profileCreator = SkinCreatorCredit(creator: creator, entry: entry)
            } label: {
                label.underline(pattern: .dot)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(catalog: "Opens \(creator.displayName)'s profile"))
        } else {
            label
        }
    }

    // MARK: - Description Section

    @ViewBuilder
    private var descriptionSection: some View {
        if let description = entry.description, !description.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader("DESCRIPTION")
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
            }
            .padding(.top, 16)
        }
    }

    // MARK: - Stats Section

    /// Dedicated stats section matching the design spec layout.
    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("STATS")

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statCard(
                    icon: "eye.fill",
                    value: entry.downloadCount.map { formatSkinDownloadCount($0) } ?? "—",
                    label: "Views"
                )
                statCard(
                    icon: "star.fill",
                    value: entry.rating.map { String(format: "%.1f", $0) } ?? "—",
                    label: "Rating"
                )
                statCard(
                    icon: "internaldrive",
                    value: entry.fileSize.map { formatFileSize($0) } ?? "—",
                    label: "Size"
                )
                statCard(
                    icon: "calendar",
                    value: entry.effectiveDate.map { formatDate($0) } ?? "—",
                    label: entry.lastUpdated == nil && entry.addedAt != nil ? "Added" : "Updated"
                )
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 20)
    }

    /// A single stat card rendered inside the stats grid.
    private func statCard(icon: String, value: String, label: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(catalog: label)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.3))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                )
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Action Section (Download & Install)

    private var actionSection: some View {
        VStack(spacing: 12) {
            switch downloadState {
            case .idle where installTracker.isInFlight(entry.id):
                // Installing from the family's variants section.
                installingIndicator

            case .idle:
                downloadButton

            case .downloading(let progress):
                downloadProgressView(progress: progress)

            case .installing:
                installingIndicator

            case .installed:
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        Text(catalog: "INSTALLED")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                            .tracking(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.black.opacity(0.5))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                    )

                    if let system = resolvedSystemForActivation {
                        activateSkinButton(system: system)
                    }

                    #if !os(tvOS)
                    if let candidate = retroArchCandidate {
                        RetroArchSendEntryButton { retroArchPresented = candidate }
                    }
                    #endif
                }

            case .failed(let message):
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.orange)
                        Text(catalog: "DOWNLOAD FAILED")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.orange)
                            .tracking(1)
                    }

                    Text(message)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.6))
                        .multilineTextAlignment(.center)

                    downloadButton
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .animation(.easeInOut(duration: 0.3), value: downloadState)
    }

    private var installingIndicator: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(SkinKitTheme.current.pink)
            Text(catalog: "INSTALLING...")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .tracking(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.black.opacity(0.5))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
        )
    }

    private var downloadButton: some View {
        Button {
            downloadTask?.cancel()
            downloadTask = Task { await downloadAndInstall() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(SkinKitTheme.current.horizontalGradient)

                Text(catalog: "DOWNLOAD & INSTALL")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                    .tracking(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func downloadProgressView(progress: Double) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(catalog: "DOWNLOADING...")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                    .tracking(1)
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black.opacity(0.5))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(SkinKitTheme.current.horizontalGradient)
                        .frame(width: geo.size.width * progress)
                        .animation(.linear(duration: 0.1), value: progress)
                }
            }
            .frame(height: 10)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.black.opacity(0.4))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                .padding(-8)
        )
        .padding(8)
    }

    // MARK: - System Tags Section

    private var systemTagsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("SUPPORTED SYSTEMS")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(entry.systems.filter { !SkinCatalogService.isLegacySystemCode($0) }, id: \.self) { system in
                        Text(DeltaSkinSystemDirectory.current.displayNameForCatalogCode(system))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .foregroundColor(.white)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.6))
                                    .overlay(Capsule().strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                            )
                    }
                }
                .padding(.horizontal, 20)
            }

            // Device support
            if !entry.deviceSupport.isEmpty {
                HStack(spacing: 12) {
                    ForEach(entry.deviceSupport, id: \.self) { device in
                        HStack(spacing: 4) {
                            Image(systemName: deviceIcon(for: device))
                                .font(.system(size: 12))
                                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                            Text(device.capitalized)
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.top, 24)
    }

    private func tagsSection(_ tags: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("TAGS")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 11, design: .rounded))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .foregroundColor(.white.opacity(0.7))
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.4))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5))
                            )
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.top, 16)
    }

    private var sourceSection: some View {
        Group {
            if let source = entry.source, !source.isEmpty,
               let sourceURL = resolvedSourceURL(from: source) {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("SOURCE")

                    #if !os(tvOS)
                    Link(destination: sourceURL) {
                        HStack {
                            Image(systemName: "safari.fill")
                                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                            Text(source)
                                .font(.system(size: 13))
                                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.black.opacity(0.4))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                        )
                    }
                    .padding(.horizontal, 20)
                    #else
                    Text(source)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.6))
                        .padding(.horizontal, 20)
                    #endif
                }
                .padding(.top, 16)
            }
        }
    }

    /// Resolves a source string into a valid HTTP(S) URL, prepending `https://` for bare domains.
    private func resolvedSourceURL(from source: String) -> URL? {
        // Trim whitespace/newlines first to avoid constructing malformed URLs.
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed) {
            if let scheme = url.scheme?.lowercased() {
                // Only allow explicit http/https schemes.
                if scheme == "http" || scheme == "https" {
                    return url
                } else {
                    // Reject non-HTTP(S) schemes (e.g. mailto:, ftp:).
                    return nil
                }
            }
        }

        // No scheme present: treat as bare domain and prepend https://.
        return URL(string: "https://\(trimmed)")
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(catalog: title)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(2)
            .foregroundColor(.white.opacity(0.4))
            .padding(.horizontal, 20)
    }

    // MARK: - System Identifier

    /// Resolves the primary system from the catalog entry's system codes.
    private var primarySystemIdentifier: DeltaSkinSystem? {
        let directory = DeltaSkinSystemDirectory.current
        // Try gameTypeIdentifier first (most specific)
        if let gameTypeId = entry.gameTypeIdentifier,
           let gameType = DeltaSkinGameType.fromAnyString(gameTypeId) {
            return directory.systemForGameType(gameType)
        }
        // Fall back to the first short code in entry.systems
        return entry.systems.lazy.compactMap {
            DeltaSkinGameType.fromAnyString($0).flatMap { directory.systemForGameType($0) }
        }.first
    }

    /// System used for the activate button and for preference writes when the catalog was opened in-game.
    private var resolvedSystemForActivation: DeltaSkinSystem? {
        activationContextSystemIdentifier ?? primarySystemIdentifier
    }

    /// Order matters: prefer runtime context first, then catalog-derived id,
    /// then layout-group siblings so cross-compatible skins (e.g. SMS skin on SG-1000) are found.
    private var systemsToQueryForInstalledSkin: [DeltaSkinSystem] {
        var result: [DeltaSkinSystem] = []
        var seen = Set<DeltaSkinSystem>()
        func appendUnique(_ id: DeltaSkinSystem?) {
            guard let id, !seen.contains(id) else { return }
            seen.insert(id)
            result.append(id)
        }
        appendUnique(activationContextSystemIdentifier)
        appendUnique(primarySystemIdentifier)
        // Also include layout-group siblings so cross-compatible skins are found
        // (e.g. SG-1000 shares "sega-ms-family" with Master System and Game Gear)
        let seedSystems = result
        for sys in seedSystems {
            if let gameType = sys.gameType {
                let group = gameType.skinLayoutGroup
                for candidate in DeltaSkinSystemDirectory.current.systems {
                    if let candidateType = candidate.gameType,
                       candidateType.skinLayoutGroup == group {
                        appendUnique(candidate)
                    }
                }
            }
        }
        return result
    }

    // MARK: - Installed Check

    /// Sets `downloadState` to `.installed` when the catalog entry matches a
    /// locally installed skin. Uses the same multi-strategy matching as the
    /// browser grid (identifier, filename, name).
    /// Delegates to the shared `isCatalogSkinInstalled` helper so the
    /// matching logic is defined in one place.
    /// Uses `availableSkins()` (reads `lastScannedSkins`) instead of `loadedSkins`
    /// to avoid the race where `loadedSkins` hasn't been updated on MainActor yet.
    private func checkIfAlreadyInstalled() async {
        // Only override when we haven't already started a download/install.
        guard downloadState == .idle else { return }

        let skins = (try? await skinManager.availableSkins()) ?? []
        let installed = isCatalogSkinInstalled(entry, in: skins)
        await MainActor.run {
            if installed, self.downloadState == .idle {
                self.downloadState = .installed
            }
        }
    }

    // MARK: - Activate Skin

    @ViewBuilder
    private func activateSkinButton(system: DeltaSkinSystem) -> some View {
        switch activationState {
        case .idle:
            Button {
                activationState = .activating
                activationTask?.cancel()
                activationTask = Task { await activateSkin(for: system) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                    Text(catalog: "SET AS ACTIVE SKIN")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        .tracking(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.4))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                )
            }
            .buttonStyle(PlainButtonStyle())

        case .activating:
            HStack(spacing: 12) {
                ProgressView()
                    .tint(SkinKitTheme.current.pink)
                Text(catalog: "ACTIVATING...")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                    .tracking(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.4))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
            )

        case .activated:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.green)
                Text(catalog: "SKIN ACTIVATED")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.green)
                    .tracking(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.4))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.green.opacity(0.5), lineWidth: 1.5))
            )

        case .failed(let message):
            VStack(spacing: 8) {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundColor(.orange.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Button {
                    activationState = .activating
                    activationTask?.cancel()
                    activationTask = Task { await activateSkin(for: system) }
                } label: {
                    Text(catalog: "RETRY")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                        .tracking(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.black.opacity(0.4))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1))
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    private func activateSkin(for system: DeltaSkinSystem) async {
        await MainActor.run {
            activationState = .activating
        }

        do {
            // Force a rescan so the just-installed skin is found
            await DeltaSkinManager.shared.reloadSkins()

            /// Match against the full installed-skin list rather than per-system results.
            /// Per-system filtering relies on `gameType` / `skinLayoutGroup`, which fails
            /// for skins whose `info.json.gameTypeIdentifier` is misconfigured (the
            /// SEGA SG-1000 thumbstick bug).  The shared matcher uses identifier,
            /// filename stem, and name fallbacks so it's immune to that misconfig.
            let allSkins = try await DeltaSkinManager.shared.availableSkins(forceRescan: false)
            ILOG("activateSkin: searching \(allSkins.count) installed skins for entry '\(entry.name)' (id: \(entry.id))")
            let matchedSkin = findMatchingInstalledSkin(for: entry, in: allSkins)

            guard !Task.isCancelled else { return }

            guard let skin = matchedSkin else {
                ELOG("activateSkin: skin '\(entry.name)' (id: \(entry.id)) not found in \(allSkins.count) installed skins")
                throw NSError(domain: "SkinCatalog", code: 1, userInfo: [NSLocalizedDescriptionKey: "Skin '\(entry.name)' not found after install. Try going back and re-entering."])
            }

            // Must match EmulatorWithSkinView.systemId so selectionChangedNotification triggers a reload.
            let prefSystem = activationContextSystemIdentifier ?? primarySystemIdentifier ?? system
            let manager = DeltaSkinSelectionManager.shared
            if let gameId = activationContextGameId {
                await manager.setSkin(skin.identifier, for: prefSystem.id, gameId: gameId, orientation: .portrait, scope: .game)
                await manager.setSkin(skin.identifier, for: prefSystem.id, gameId: gameId, orientation: .landscape, scope: .game)
            } else {
                await manager.setSkin(skin.identifier, for: prefSystem.id, orientation: .portrait, scope: .system)
                await manager.setSkin(skin.identifier, for: prefSystem.id, orientation: .landscape, scope: .system)
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    activationState = .activated
                }
            }
            ILOG("SkinCatalogDetailView: Activated skin '\(skin.name)' for \(prefSystem) (gameId: \(activationContextGameId ?? "nil"))")
        } catch is CancellationError {
            // Task was cancelled (e.g. view dismissed) — don't update state
            return
        } catch {
            ELOG("SkinCatalogDetailView: Failed to activate skin: \(error)")
            await MainActor.run {
                activationState = .failed(error.localizedDescription)
            }
        }
    }

    /// Checks whether a skin supports the given orientation on the current device.
    /// Mirrors the same logic used in `SystemSkinSelectionView.skinSupportsOrientation`.
    private func skinSupportsOrientation(_ skin: any DeltaSkinProtocol, orientation: SkinOrientation) -> Bool {
        let device: DeltaSkinDevice
        #if os(tvOS)
        device = .ipad
        #else
        device = UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone
        #endif
        for display in [DeltaSkinDisplayType.standard, .edgeToEdge] {
            let traits = DeltaSkinTraits(device: device, displayType: display, orientation: orientation.deltaSkinOrientation)
            if skin.supports(traits) { return true }
        }
        return false
    }

    // MARK: - Skin Matching

    /// Delegates to the shared `matchingInstalledSkin(for:in:)` helper so the
    /// matching logic is defined in a single place.
    private func findMatchingInstalledSkin(for entry: SkinCatalogEntry, in skins: [any DeltaSkinProtocol]) -> (any DeltaSkinProtocol)? {
        matchingInstalledSkin(for: entry, in: skins)
    }

    // MARK: - Download & Install Logic

    private func downloadAndInstall() async {
        guard !Task.isCancelled else { return }

        // One install per entry at a time, shared with the family's per-variant install and
        // "Install all": a second import of the same file would replace the skin under the first.
        let entryId = entry.id
        let claimed = await MainActor.run { () -> Bool in
            guard SkinCatalogInstallTracker.shared.begin(entryId) else { return false }
            downloadState = .downloading(progress: 0)
            return true
        }
        guard claimed else {
            ILOG("SkinCatalogDetailView: '\(entry.name)' is already installing; not starting another")
            return
        }
        defer { Task { @MainActor in SkinCatalogInstallTracker.shared.end(entryId) } }

        do {
            // Download the skin file with progress
            let localURL = try await downloadSkin()
            defer { try? FileManager.default.removeItem(at: localURL) }

            // Check for cancellation before proceeding to install
            guard !Task.isCancelled else {
                await MainActor.run { downloadState = .idle }
                return
            }

            // Install via DeltaSkinManager
            await MainActor.run {
                downloadState = .installing
            }

            // Import the file, then write a `<stem>.skinmeta` sidecar so the override registry can
            // authoritatively map this skin back to the catalog systems even if
            // `info.json.gameTypeIdentifier` is misconfigured (the SEGA SG-1000 thumbstick skin bug).
            try await DeltaSkinManager.shared.installCatalogSkin(from: localURL, entry: entry, familyIndex: familyIndex)

            await MainActor.run {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    downloadState = .installed
                }
            }

            ILOG("SkinCatalogDetailView: Successfully installed skin '\(entry.name)'")
        } catch {
            guard !Task.isCancelled else {
                await MainActor.run { downloadState = .idle }
                return
            }
            ELOG("SkinCatalogDetailView: Failed to install skin '\(entry.name)': \(error)")
            await MainActor.run {
                downloadState = .failed(error.localizedDescription)
            }
        }
    }

    /// Downloads the skin file to a temporary location with progress (SkinCatalogKit's downloader).
    private func downloadSkin() async throws -> URL {
        // Save as `entry.preferredLocalDownloadFileName()` so `DeltaSkins/` import keeps a `.deltaskin` suffix for scanning.
        let destURL = FileManager.default.temporaryDirectory.appendingPathComponent(entry.preferredLocalDownloadFileName())
        try await URLSessionSkinStoreDownloader().download(from: entry.downloadURL, to: destURL) { progress in
            Task { @MainActor in
                downloadState = .downloading(progress: progress)
            }
        }
        return destURL
    }

    // MARK: - Helpers

    private func formatFileSize(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1.0 {
            return String(format: "%.1f MB", mb)
        }
        let kb = Double(bytes) / 1_024.0
        return String(format: "%.0f KB", kb)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()

    private func formatDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    private func deviceIcon(for device: String) -> String {
        switch device.lowercased() {
        case "iphone": return "iphone"
        case "ipad":   return "ipad"
        case "tv":     return "appletv"
        default:       return "display"
        }
    }
}
#endif
