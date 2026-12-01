#if canImport(UIKit)
import SkinKitCore
import SkinKitManager
import SkinCatalogKit
//
//  TVOSSkinCatalogBrowserView.swift
//  PVUIBase
//
//  tvOS-specific skin catalog browser.
//  Uses an App Store–style layout with horizontal scrolling rows for
//  "Popular", "New", and "By System" sections.
//  Focus-based navigation is fully compatible with the Siri Remote.
//
//  Issue: #2518
//

#if os(tvOS)
import SwiftUI

// MARK: - TVOSSkinCatalogBrowserView

/// tvOS skin catalog browser with App Store–style horizontal sections.
///
/// All skins come from the remote catalog — no document picker is available on tvOS.
/// Download and install is handled by `SkinCatalogDetailView` via `DeltaSkinManager`.
public struct TVOSSkinCatalogBrowserView: View {

    private var store: SkinCatalogStoreHost?
    private let activationContextSystemIdentifier: DeltaSkinSystem?
    private let activationContextGameId: String?

    // MARK: - State

    @State private var catalog: [SkinCatalogEntry] = []
    /// Family facts over the whole catalog; rows group their entries with it.
    @State private var familyIndex = SkinFamilyIndex(entries: [])
    @State private var storeListing: SkinStoreListing?
    @State private var hostCatalogGeneration = 0
    @State private var hostIsRefreshing = false
    @State private var offlineMessage: String?
    @State private var availableSystems: [String] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var selectedSystem: String?
    @State private var glowIntensity: CGFloat = 0.5
    @State private var spinnerRotation: Double = 0
    @State private var searchTask: Task<Void, Never>?
    /// The creator directory, once fetched, so the profile is the claimed one. Until then (or
    /// offline) it is the minimal profile from the entry's own `author`/`creator`.
    @State private var creatorIndex: SkinCreatorIndex?
    /// The creator whose profile page is open.
    @State private var profileCreator: SkinCreatorCredit?
    /// The creators the user follows, for the row and the Following chip.
    @ObservedObject private var followStore = CreatorFollowStore.shared
    /// Installed skins, so the row leaves out what the user already has.
    @ObservedObject private var skinManager = DeltaSkinManager.shared
    /// The host store's policy, when it sets one: the row lists only what the policy can install.
    @Environment(\.skinStorePolicy) private var storePolicy
    /// "New from creators you follow", independent of the system filter and search.
    @State private var followFeed = SkinFollowFeed(items: [])
    /// The Following chip: only skins by creators the user follows.
    @State private var followingOnly = false

    // MARK: - Init

    /// Creates the browser, optionally pre-filtering to a system.
    public init(
        preselectedSystem: String? = nil,
        activationContextSystemIdentifier: DeltaSkinSystem? = nil,
        activationContextGameId: String? = nil
    ) {
        _selectedSystem = State(initialValue: preselectedSystem)
        self.activationContextSystemIdentifier = activationContextSystemIdentifier
        self.activationContextGameId = activationContextGameId
    }

    public init(store: SkinCatalogStoreHost) {
        self.init()
        self.store = store
    }

    @ViewBuilder
    private func catalogDetailDestination(for family: SkinFamily) -> some View {
        SkinCatalogDetailView(
            entry: family.primary,
            family: family,
            familyIndex: familyIndex,
            store: store,
            activationContextSystemIdentifier: activationContextSystemIdentifier,
            activationContextGameId: activationContextGameId
        )
    }

    /// "View <creator>'s profile" for a long press on a card. A card is one focus target, so the
    /// credit line on it cannot be a button of its own; the detail view's credit row is the other
    /// way in.
    @ViewBuilder
    private func creatorProfileMenu(for family: SkinFamily) -> some View {
        ForEach((creatorIndex ?? SkinCreatorIndex.empty).credits(in: family)) { credit in
            Button {
                profileCreator = credit
            } label: {
                Label("View \(credit.creator.displayName)'s profile", systemImage: "person.crop.circle")
            }
            let slug = credit.creator.slug
            if followStore.isFollowing(slug) {
                Button { followStore.unfollow(slug) } label: {
                    Label("Unfollow \(credit.creator.displayName)", systemImage: "person.badge.minus")
                }
            } else {
                Button {
                    let unresolved = (creatorIndex ?? .empty).unresolvedAuthor(for: credit.entry)
                    followStore.follow(slug, unresolvedAuthor: unresolved)
                } label: {
                    Label("Follow \(credit.creator.displayName)", systemImage: "person.badge.plus")
                }
            }
        }
    }

    // MARK: - Derived data

    /// Expanded system filter codes based on shared skin-layout groups.
    ///
    /// For example, selecting `genesis` also includes `segacd` and `32x`.
    private var selectedSystemFilterCodes: Set<String>? {
        guard let selectedSystem else { return nil }
        return DeltaSkinSystemDirectory.current.relatedCatalogSystemCodes(selectedSystem)
    }

    /// The variants a host can install from this category. A family can span retargeting policies.
    private var familyScope: [SkinCatalogEntry] {
        storeListing?.entries(inSection: selectedSystem) ?? catalog
    }

    /// Catalog entries after applying the optional selected-system filter.
    private var filteredCatalog: [SkinCatalogEntry] {
        var base = familyScope
        if followingOnly {
            let following = followStore.followedSlugs
            let directory = creatorIndex ?? .empty
            base = base.filter { directory.slug(for: $0).map(following.contains) ?? false }
        }
        guard store == nil, let filterCodes = selectedSystemFilterCodes else { return base }
        return base.filter { entry in
            let entryCodes = Set(entry.systems.map { $0.lowercased() })
            return !entryCodes.isDisjoint(with: filterCodes)
        }
    }

    /// Complete families with at least one member passing the system filter. Shelves are cut by
    /// family, after grouping, so a card never arrives missing members.
    private var filteredFamilies: [SkinFamily] {
        familyIndex.families(containing: filteredCatalog, in: familyScope)
    }

    private var popularFamilies: [SkinFamily] {
        Array(filteredFamilies.sorted { $0.totalDownloadCount > $1.totalDownloadCount }.prefix(12))
    }

    private var newDesigns: [SkinCatalogDesign] {
        let recent = filteredFamilies.sorted { ($0.effectiveDate ?? .distantPast) > ($1.effectiveDate ?? .distantPast) }
        return Array(SkinCatalogDesign.grouped(recent).prefix(12))
    }

    private var familiesBySystem: [(system: String, families: [SkinFamily])] {
        // Group by the primary member's first non-legacy system code (normalized to lowercase), so
        // a family spanning systems shows once, whole.
        let grouped = Dictionary(grouping: filteredFamilies) { family -> String in
            family.primary.systems
                .map { $0.lowercased() }
                .first { !SkinCatalogService.isLegacySystemCode($0) }
                ?? "other"
        }
        return grouped
            .filter { !SkinCatalogService.isLegacySystemCode($0.key) }
            .map { (system: $0.key, families: $0.value) }
            .sorted { $0.system < $1.system }
    }

    private var searchResults: [SkinCatalogEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        if let storeListing {
            let matches = storeListing.entries(inSection: selectedSystem, matching: q)
            guard followingOnly else { return matches }
            let visibleIDs = Set(filteredCatalog.map(\.id))
            return matches.filter { visibleIDs.contains($0.id) }
        }
        return filteredCatalog.filter {
            $0.name.lowercased().contains(q)
            || ($0.author?.lowercased().contains(q) ?? false)
            || $0.systems.contains(where: { $0.lowercased().contains(q) })
            || $0.tags.contains(where: { $0.lowercased().contains(q) })
        }
    }

    // MARK: - Body

    public var body: some View {
        if let store {
            SkinStoreInstallerReader(installer: store.installer) { installer in
                browser(hostInstalledIDs: installer.installedIds)
            }
            .environment(\.skinStorePolicy, store.policy)
            .environment(\.skinStoreInstalledRecord, store.installer.installedRecord)
        } else {
            browser(hostInstalledIDs: [])
        }
    }

    private func browser(hostInstalledIDs: Set<String>) -> some View {
        ZStack {
            SkinKitTheme.current.background()
                .ignoresSafeArea()

            if isLoading {
                loadingView
            } else if let error = errorMessage {
                errorView(message: error)
            } else if !searchText.isEmpty {
                searchResultsView
            } else {
                catalogContentView
            }
        }
        .skinKitBackdropColorScheme()
        .navigationTitle(store == nil ? "Browse Skins" : "Skin Store")
        .toolbar {
            if store != nil {
                Button {
                    Task { await loadCatalog(forceRefresh: true) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(hostIsRefreshing)
            }
        }
        .searchable(text: $searchText, prompt: store == nil ? "Search by name, author, or tag" : "Search by name, author, tag, or source")
        .onAppear {
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                glowIntensity = 0.8
            }
            Task { await loadCatalog() }
            // The scan is deferred by default, so loadedSkins may be empty. The follow row leaves out
            // installed skins, so scan before it is built (it rebuilds when the count changes).
            if store == nil && !skinManager.skinsAreLoaded {
                Task {
                    _ = try? await skinManager.availableSkins(forceRescan: false)
                }
            }
        }
        .skinCreatorProfile(
            $profileCreator,
            store: store,
            activationContextSystemIdentifier: activationContextSystemIdentifier,
            activationContextGameId: activationContextGameId
        )
        .task {
            creatorIndex = try? await SkinCreatorDirectory.shared.index()
            if let creatorIndex { followStore.resolveAuthors(using: creatorIndex) }
        }
        .task(id: followShelfKey(hostInstalledIDs)) {
            await refreshFollowShelf(hostInstalledIDs)
        }
        .onChange(of: searchText) { _ in
            scheduleSearchUpdate()
        }
    }

    // MARK: - Main catalog content

    private var catalogContentView: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 40) {
                // System filter chips (horizontal)
                if let offlineMessage {
                    Text(offlineMessage).padding(.horizontal, 60)
                }
                if !availableSystems.isEmpty || storeListing != nil {
                    systemFilterRow
                }

                // Followed creators' new skins
                if showsFollowRow {
                    followRow
                }

                // Most viewed section
                if !popularFamilies.isEmpty {
                    sectionRow(title: "MOST VIEWED", designs: popularFamilies.map(SkinCatalogDesign.family))
                }

                // New / Recently Updated section
                if !newDesigns.isEmpty {
                    sectionRow(title: "NEW & UPDATED", designs: newDesigns)
                }

                // Your skins: stats and badges, above the long by-system rows
                if let store {
                    SkinAchievementsCard(store: store, listing: storeListing, catalogGeneration: hostCatalogGeneration)
                        .padding(.horizontal, 60)
                } else {
                    SkinAchievementsCard()
                        .padding(.horizontal, 60)
                }

                if let store, let listing = storeListing {
                    ForEach(listing.categories) { category in
                        if selectedSystem == nil || selectedSystem == category.id {
                            let members = filteredCatalog.filter { listing.sectionId(for: $0) == category.id }
                            let families = familyIndex.families(containing: members, in: listing.entries(inSection: category.id))
                            if !families.isEmpty {
                                sectionRow(title: store.categoryTitle(category.section), designs: families.map(SkinCatalogDesign.family))
                            }
                        }
                    }
                } else if store == nil {
                    ForEach(familiesBySystem, id: \.system) { item in
                        if selectedSystem == nil || selectedSystemFilterCodes?.contains(item.system) == true {
                            sectionRow(title: DeltaSkinSystemDirectory.current.displayNameForCatalogCode(item.system), designs: item.families.map(SkinCatalogDesign.family))
                        }
                    }
                }
            }
            .padding(.vertical, 40)
        }
    }

    // MARK: - Follow row

    private var showsFollowRow: Bool {
        !followFeed.isEmpty && !followingOnly && selectedSystem == nil
    }

    /// "New from creators you follow", a horizontal row at the top (follow creators spec §3). Opening
    /// a card from it counts as having looked at the row, which clears the badge.
    private var followRow: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                sectionHeader("NEW FROM CREATORS YOU FOLLOW")
                if followFeed.unseenCount > 0 {
                    Text("\(followFeed.unseenCount)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(SkinKitTheme.current.pink))
                        .accessibilityLabel("\(followFeed.unseenCount) new")
                }
            }
            .padding(.leading, 60)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(followFeed.items.prefix(12)) { item in
                        NavigationLink(destination: catalogDetailDestination(for: item.family).onAppear { markShelfSeen() }) {
                            TVOSSkinCard(family: item.family, glowIntensity: glowIntensity,
                                         installed: store?.isInstalled(item.family) ?? false)
                                .overlay(alignment: .topLeading) {
                                    if item.isUnseen {
                                        Circle()
                                            .fill(SkinKitTheme.current.pink)
                                            .frame(width: 18, height: 18)
                                            .padding(12)
                                            .accessibilityLabel("New")
                                    }
                                }
                        }
                        .skinKitFocusButtonStyle(focusScale: 1.08, cornerRadius: 16)
                        .contextMenu { creatorProfileMenu(for: item.family) }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 16)
            }
        }
    }

    /// Everything the row depends on, so `.task(id:)` rebuilds it when any of it changes.
    private struct FollowShelfKey: Hashable {
        var followed: Set<String>
        var seenThrough: Date?
        var hostCatalogGeneration: Int
        var hostInstalledIDs: Set<String>
        var installedCount: Int
        var skinsAreLoaded: Bool
        var creatorCount: Int
        var isLoading: Bool
        var policyShelves: [String]
    }

    private func followShelfKey(_ hostInstalledIDs: Set<String>) -> FollowShelfKey {
        FollowShelfKey(
            followed: followStore.followedSlugs,
            seenThrough: followStore.shelfSeenThrough,
            hostCatalogGeneration: hostCatalogGeneration,
            hostInstalledIDs: hostInstalledIDs,
            installedCount: store == nil ? skinManager.installedPackages.count : 0,
            skinsAreLoaded: store != nil || skinManager.skinsAreLoaded,
            creatorCount: creatorIndex?.creators.count ?? -1,
            isLoading: isLoading,
            policyShelves: storePolicy?.sections.map(\.id) ?? []
        )
    }

    @MainActor
    private func refreshFollowShelf(_ hostInstalledIDs: Set<String>) async {
        guard !followStore.followedSlugs.isEmpty else {
            followFeed = SkinFollowFeed(items: [])
            return
        }
        if let store {
            followFeed = SkinFollowShelf.feed(
                catalog: SkinCatalog(skins: catalog),
                creators: creatorIndex,
                store: followStore,
                policy: store.policy,
                installedIDs: hostInstalledIDs,
                familyIndex: familyIndex
            )
            return
        }
        // Until the local skins are scanned the shelf can't tell what is installed.
        guard skinManager.skinsAreLoaded else { return }
        guard let whole = try? await SkinCatalogService.shared.catalog() else { return }
        followFeed = SkinFollowShelf.feed(
            catalog: whole,
            creators: creatorIndex,
            store: followStore,
            policy: storePolicy,
            loadedSkins: skinManager.installedPackages
        )
    }

    /// The user opened the row: the badge clears. Not called on appear, or it could never show.
    private func markShelfSeen() {
        if let newest = followFeed.newestDate {
            followStore.markShelfSeen(through: newest)
        }
    }

    // MARK: - System filter row

    private var systemFilterRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(store == nil ? "FILTER BY SYSTEM" : "CATEGORIES")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    systemChip("All", isSelected: selectedSystem == nil) {
                        withAnimation { selectedSystem = nil }
                    }
                    if let store, let listing = storeListing {
                        ForEach(listing.categories) { category in
                            systemChip(store.categoryTitle(category.section), isSelected: selectedSystem == category.id) {
                                withAnimation { selectedSystem = selectedSystem == category.id ? nil : category.id }
                            }
                        }
                    } else {
                        ForEach(availableSystems, id: \.self) { system in
                            systemChip(DeltaSkinSystemDirectory.current.displayNameForCatalogCode(system), isSelected: selectedSystem == system) {
                                withAnimation { selectedSystem = (selectedSystem == system) ? nil : system }
                            }
                        }
                    }
                    // Only creators the user follows. Shown once they follow someone (or while it is on).
                    if followingOnly || !followStore.followedSlugs.isEmpty {
                        systemChip("Following", isSelected: followingOnly) {
                            withAnimation { followingOnly.toggle() }
                            if followingOnly { markShelfSeen() }
                        }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 8)
            }
        }
        .padding(.leading, 60)
    }

    private func systemChip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .tracking(1)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .foregroundColor(isSelected ? .white : .white.opacity(0.6))
                .background(
                    Capsule()
                        .fill(isSelected ? Color.black.opacity(0.7) : Color.black.opacity(0.3))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? AnyShapeStyle(SkinKitTheme.current.gradient) : AnyShapeStyle(Color.white.opacity(0.2)),
                                    lineWidth: isSelected ? 2 : 0.5
                                )
                        )
                )
                .shadow(color: isSelected ? SkinKitTheme.current.pink.opacity(0.5) : .clear, radius: 6)
        }
        .skinKitFocusButtonStyle(focusScale: 1.05, cornerRadius: 30)
    }

    // MARK: - Horizontal section row

    private func sectionRow(title: String, designs: [SkinCatalogDesign]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(title)
                .padding(.leading, 60)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(designs) { design in
                        switch design {
                        case .line(let line, let layouts):
                            SkinCatalogLineLink(line: line, layouts: layouts, isInstalled: { layout in
                                store?.isInstalled(layout) ?? layout.members.contains { isCatalogSkinInstalled($0, in: skinManager.installedPackages) }
                            }) { layout in
                                catalogDetailDestination(for: layout)
                            }
                            .skinKitFocusButtonStyle(focusScale: 1.08, cornerRadius: 16)
                        case .family(let family):
                            NavigationLink(destination: catalogDetailDestination(for: family)) {
                                TVOSSkinCard(family: family, glowIntensity: glowIntensity, installed: store?.isInstalled(family) ?? false)
                            }
                            .skinKitFocusButtonStyle(focusScale: 1.08, cornerRadius: 16)
                            .contextMenu { creatorProfileMenu(for: family) }
                        }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 16)
            }
        }
    }

    // MARK: - Search results

    private var searchResultsView: some View {
        Group {
            if searchResults.isEmpty {
                emptySearchView
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 280, maximum: 320), spacing: 30)],
                        spacing: 30
                    ) {
                        ForEach(familyIndex.families(containing: searchResults, in: familyScope)) { family in
                            NavigationLink(destination: catalogDetailDestination(for: family)) {
                                TVOSSkinCard(family: family, glowIntensity: glowIntensity, installed: store?.isInstalled(family) ?? false)
                            }
                            .skinKitFocusButtonStyle(focusScale: 1.08, cornerRadius: 16)
                            .contextMenu { creatorProfileMenu(for: family) }
                        }
                    }
                    .padding(60)
                }
            }
        }
    }

    private var emptySearchView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 80))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .shadow(color: SkinKitTheme.current.pink.opacity(0.5), radius: 6)

            Text("NO RESULTS")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .tracking(2)

            Text("No skins match \"\(searchText)\".")
                .font(.system(size: 24))
                .foregroundColor(.white.opacity(0.7))
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Loading view

    private var loadingView: some View {
        VStack(spacing: 32) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(SkinKitTheme.current.horizontalGradient, lineWidth: 6)
                    .frame(width: 100, height: 100)
                    .blur(radius: 3 * glowIntensity)

                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(SkinKitTheme.current.horizontalGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(spinnerRotation))
                    .shadow(color: SkinKitTheme.current.pink.opacity(0.7), radius: 6)
                    .onAppear {
                        withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                            spinnerRotation = 360
                        }
                    }
            }

            Text("LOADING CATALOG")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .tracking(3)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Error view

    private func errorView(message: String) -> some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "wifi.slash")
                .font(.system(size: 80))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .shadow(color: SkinKitTheme.current.pink.opacity(0.7), radius: 6)

            Text("CATALOG UNAVAILABLE")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .tracking(2)

            Text(message)
                .font(.system(size: 24))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 80)

            Button {
                Task { await loadCatalog() }
            } label: {
                Text("TRY AGAIN")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.black.opacity(0.6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(SkinKitTheme.current.gradient, lineWidth: 2)
                            )
                    )
                    .shadow(color: SkinKitTheme.current.pink.opacity(0.5), radius: 8)
            }
            .skinKitFocusButtonStyle()

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }

    // MARK: - Section header

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 28, weight: .bold, design: .rounded))
            .foregroundStyle(SkinKitTheme.current.horizontalGradient)
            .tracking(2)
            .shadow(color: SkinKitTheme.current.pink.opacity(glowIntensity * 0.4), radius: 3)
    }

    // MARK: - Data loading

    @MainActor
    private func loadCatalog(forceRefresh: Bool = false) async {
        await MainActor.run {
            isLoading = storeListing == nil
            errorMessage = nil
        }

        if let store {
            guard !hostIsRefreshing else { return }
            hostIsRefreshing = true
            defer { hostIsRefreshing = false }
            if storeListing == nil, let cached = await store.service.cachedCatalog() {
                applyStoreCatalog(cached, store: store)
            }
            do {
                let loaded = try await store.service.load(forceRefresh: forceRefresh)
                applyStoreCatalog(loaded.catalog, store: store)
                offlineMessage = loaded.error.map(store.describeError) ?? loaded.networkError
            } catch {
                if storeListing == nil { errorMessage = store.describeError(error) }
                else { offlineMessage = store.describeError(error) }
            }
            isLoading = false
            return
        }

        do {
            // Hidden sample/mature entries are dropped before grouping; labels come from the full catalog.
            let skinCatalog = try await SkinCatalogService.shared.visibleCatalog()
            let index = try await SkinCatalogService.shared.familyIndex()
            let systems = try await SkinCatalogService.shared.availableSystems()

            await MainActor.run {
                catalog = skinCatalog.skins
                familyIndex = index
                availableSystems = systems
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    @MainActor
    private func applyStoreCatalog(_ source: SkinCatalog, store: SkinCatalogStoreHost) {
        let listing = SkinStoreListing(entries: source.skins, policy: store.policy, device: store.device)
        let index = source.familyIndex
        storeListing = listing
        catalog = listing.entries
        hostCatalogGeneration += 1
        familyIndex = index
        store.installer.familyIndex = index
        if let selectedSystem, !listing.categories.contains(where: { $0.id == selectedSystem }) {
            self.selectedSystem = nil
        }
        isLoading = false
    }

    private func scheduleSearchUpdate() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            // Search filtering is computed from catalog state directly.
        }
    }
}

// MARK: - TVOSSkinCard

/// A large card for the tvOS skin catalog — optimised for 10-foot viewing.
private struct TVOSSkinCard: View {
    let family: SkinFamily
    let glowIntensity: CGFloat

    private var entry: SkinCatalogEntry { family.primary }

    var installed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            thumbnailView
                .frame(width: 280, height: 180)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    if installed {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.white, .green)
                            .padding(8)
                            .accessibilityLabel("Installed")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    SkinFamilyBadge(family: family, fontSize: 14)
                        .padding(8)
                }

            VStack(alignment: .leading, spacing: 6) {
                Text(family.name)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(family.creditLine)
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    // System tags (up to 2, excluding legacy codes)
                    let validSystems = entry.systems
                        .map { $0.lowercased() }
                        .filter { !SkinCatalogService.isLegacySystemCode($0) }
                    ForEach(validSystems.prefix(2), id: \.self) { system in
                        Text(DeltaSkinSystemDirectory.current.displayNameForCatalogCode(system))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .tracking(0.5)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.5))
                                    .overlay(Capsule().strokeBorder(SkinKitTheme.current.gradient, lineWidth: 0.5))
                            )
                            .foregroundColor(.white.opacity(0.8))
                    }

                    Spacer()

                    if family.totalDownloadCount > 0 {
                        let count = family.totalDownloadCount
                        HStack(spacing: 4) {
                            Image(systemName: "eye")
                                .font(.system(size: 14))
                            Text(formatSkinDownloadCount(count))
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white.opacity(0.5))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: 280)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.black.opacity(0.4))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(SkinKitTheme.current.gradient, lineWidth: 1)
                )
                .shadow(color: SkinKitTheme.current.purple.opacity(0.3), radius: 8)
        )
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let url = entry.thumbnailURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .empty:
                    placeholderThumbnail
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholderThumbnail
                @unknown default:
                    placeholderThumbnail
                }
            }
        } else {
            placeholderThumbnail
        }
    }

    private var placeholderThumbnail: some View {
        ZStack {
            Color.black.opacity(0.3)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 50))
                .foregroundStyle(SkinKitTheme.current.horizontalGradient)
                .shadow(color: SkinKitTheme.current.pink.opacity(0.5), radius: 6)
        }
    }
}

#endif
#endif
