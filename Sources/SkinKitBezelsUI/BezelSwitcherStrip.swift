//
//  BezelSwitcherStrip.swift
//  SkinKitBezels
//
//  The pause menu's TV switcher: a strip over the paused game, which shows each TV as it is
//  stepped onto.
//

#if os(iOS) || os(tvOS)
import Combine
import SkinKitBezels
import SwiftUI

/// The strip itself: the list of TVs and its buttons. It owns nothing; `BezelSwitcherHost`
/// holds the model and does the saving.
public struct BezelSwitcherStrip: View {
    @Binding var model: BezelSwitcherModel
    /// What an item is called: "Off", "Automatic · Living Room TV", a TV's name, "Library".
    let name: (BezelSwitcherModel.Item) -> String
    let isLoading: Bool
    let showsThisGameOnly: Bool
    /// Name the controller's buttons beside the actions.
    let showsControllerHints: Bool
    let supportsRoomLight: Bool
    /// Where the player sits in front of a built-in TV; `nil` hides the Seat button.
    let seat: Binding<TVBezelSeat>?
    let processing: BezelProcessingStatus?
    let disabled: Binding<Set<BezelEffect>>?
    let onKeep: () -> Void
    let onCancel: () -> Void
    let onMore: () -> Void

    #if os(tvOS)
    @FocusState private var focusedItem: String?
    /// Which focus changes are the player choosing a TV.
    @State private var focus = BezelStripFocus()

    /// How many times, and how far apart, the strip asks for focus when it opens.
    private static let focusAttempts = 20
    private static let focusRetryDelay: Duration = .milliseconds(50)
    #endif

    public init(model: Binding<BezelSwitcherModel>, name: @escaping (BezelSwitcherModel.Item) -> String,
                isLoading: Bool, showsThisGameOnly: Bool, showsControllerHints: Bool, supportsRoomLight: Bool = true,
                seat: Binding<TVBezelSeat>? = nil,
                processing: BezelProcessingStatus? = nil, disabled: Binding<Set<BezelEffect>>? = nil,
                onKeep: @escaping () -> Void, onCancel: @escaping () -> Void, onMore: @escaping () -> Void) {
        self.processing = processing
        self.disabled = disabled
        _model = model
        self.seat = seat
        self.name = name
        self.isLoading = isLoading
        self.showsThisGameOnly = showsThisGameOnly
        self.showsControllerHints = showsControllerHints
        self.supportsRoomLight = supportsRoomLight
        self.onKeep = onKeep
        self.onCancel = onCancel
        self.onMore = onMore
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var body: some View {
        #if os(iOS)
        VStack(spacing: 4) {
            header
            choices
            Divider()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let seat {
                        Menu {
                            Picker("Zoom", selection: seat) {
                                ForEach(TVBezelSeat.allCases, id: \.self) { value in
                                    Text(value.displayName).tag(value)
                                }
                            }
                        } label: {
                            Label(seat.wrappedValue.displayName, systemImage: "viewfinder")
                                .frame(minHeight: 44).padding(.horizontal, 8)
                        }
                        .accessibilityLabel("Zoom")
                        .accessibilityValue(seat.wrappedValue.displayName)
                    }
                    if supportsRoomLight {
                        Button { model.lightsRoom.toggle() } label: {
                            if showsControllerHints { Image(systemName: "x.circle") }
                            Label("Room light", systemImage: model.lightsRoom ? "lightbulb.fill" : "lightbulb")
                                .foregroundStyle(model.lightsRoom ? Color.accentColor : .secondary)
                                .frame(minHeight: 44).padding(.horizontal, 8)
                        }
                        .accessibilityValue(model.lightsRoom ? Text("On") : Text("Off"))
                    }
                    if model.selection.group != .more, let processing, let disabled {
                        BezelProcessingControls(status: processing, disabled: disabled).effectButtons
                    }
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
            }
            .frame(minHeight: 44)
        }
        .padding(.vertical, 6)
        .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.primary.opacity(0.12)).allowsHitTesting(false))
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        #else
        VStack(spacing: 10) {
            choices
            if model.selection.group != .more, let processing, let disabled {
                BezelProcessingControls(status: processing, disabled: disabled).focusSection()
            }
            actionRows.padding(.horizontal, 16).focusSection()
        }
        .padding(.vertical, 12)
        .background(.regularMaterial)

        .defaultFocus($focusedItem, model.selection.id)
        .task {
            // The host disables the control that opened the strip, and tvOS leaves focus on it
            // until something asks for it: left and right then do nothing. Take it, and keep
            // asking until it has arrived on the list once.
            for _ in 0..<Self.focusAttempts {
                guard !focus.isOnList else { break }
                focusedItem = model.selection.id
                try? await Task.sleep(for: Self.focusRetryDelay)
            }
        }
        .onChange(of: focusedItem) { _, id in
            switch focus.focusChanged(to: id, selection: model.selection.id) {
            case .none: break
            case .moveFocus(let id): focusedItem = id
            case .select(let id): model.select(id: id)
            }
        }
        .onExitCommand(perform: onCancel)
        #endif
    }

    private var choices: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.items) { item in
                        chip(item).id(item.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            #if os(tvOS)
            .focusSection()
            #endif
            .onAppear { proxy.scrollTo(model.selection.id, anchor: .center) }
            .onChange(of: model.selection.id) { _, id in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { proxy.scrollTo(id) }
            }
        }
    }

    #if os(iOS)
    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onCancel) {
                Image(systemName: showsControllerHints ? "b.circle" : "xmark").frame(width: 44, height: 44)
            }.foregroundStyle(.primary).accessibilityLabel("Cancel")
            VStack(alignment: .leading, spacing: 1) {
                Text(name(model.selection)).font(.headline)
                if model.selection.group == .more {
                    EmptyView()
                } else if isLoading {
                    Text("Loading preview…")
                } else if model.selection.group == .shaderPresets, disabled?.wrappedValue.contains(.screenEffects) == true {
                    Text("Frame only · Screen effects off")
                } else if model.selection.group != .more, let processing, let disabled {
                    Text(BezelProcessingControls(status: processing, disabled: disabled).rendererName)
                }
            }
            .font(.caption).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsThisGameOnly {
                Menu {
                    Picker("Apply to", selection: $model.thisGameOnly) {
                        Text("All games").tag(false)
                        Text("This game only").tag(true)
                    }
                } label: {
                    if showsControllerHints { Image(systemName: "y.circle") }
                    ViewThatFits(in: .horizontal) {
                        Label(model.thisGameOnly ? "This game" : "All games", systemImage: model.thisGameOnly ? "gamecontroller" : "square.stack")
                            .fixedSize()
                        Image(systemName: model.thisGameOnly ? "gamecontroller" : "square.stack")
                    }.frame(minWidth: 44, minHeight: 44)
                }
                .tint(.primary)
                .accessibilityLabel("Apply to")
                .accessibilityValue(model.thisGameOnly ? Text("This game") : Text("All games"))
            }
            Button(action: model.selection.group == .more ? onMore : onKeep) {
                HStack(spacing: 4) {
                    if showsControllerHints { Image(systemName: "a.circle") }
                    Text(model.selection.group == .more ? "Library" : "Apply").fixedSize()
                }
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).frame(minHeight: 44)
            .tint(.indigo)
        }.font(.subheadline.weight(.semibold)).padding(.horizontal, 12)
    }
    #endif

    @ViewBuilder
    private var actionRows: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                confirmationActions
                if isLoading { ProgressView() }
                Spacer(minLength: 8)
                optionActions
            }
            .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 8) {
                confirmationActions
                if isLoading { ProgressView() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { optionActions }
                }
                .frame(minWidth: 80)
            }
            .fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    confirmationActions
                    if isLoading { ProgressView() }
                    optionActions
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var confirmationActions: some View {
        if model.selection.group == .more {
            action(String(localized: "Library"), hint: "a.circle", perform: onMore)
        } else {
            action(String(localized: "Apply"), hint: "a.circle", perform: onKeep)
        }
        action(String(localized: "Cancel"), hint: "b.circle", perform: onCancel)
    }

    @ViewBuilder
    private var optionActions: some View {
        if showsThisGameOnly {
            action(model.thisGameOnly ? String(localized: "This game only: On") : String(localized: "This game only: Off"),
                   hint: "y.circle") { model.thisGameOnly.toggle() }
        }
        if supportsRoomLight {
            action(model.lightsRoom ? String(localized: "Room light: On") : String(localized: "Room light: Off"),
                   hint: "x.circle") { model.lightsRoom.toggle() }
        }
        if let seat {
            // No controller button is left for it: it is tapped, or reached by focus.
            action(String(localized: "Seat: \(seat.wrappedValue.displayName)"), hint: nil) {
                seat.wrappedValue = seat.wrappedValue.nextCloser
            }
        }
    }

    private func symbol(_ item: BezelSwitcherModel.Item) -> String {
        if model.selection.id == item.id { return "checkmark.circle.fill" }
        switch item.group {
        case .basics: return item.id == ExternalDisplayBezelRules.noBezelID ? "nosign" : "wand.and.stars"
        case .builtIn: return "tv"
        case .shaderPresets: return "sparkles.tv"
        case .yours: return "photo"
        case .more: return "square.grid.2x2"
        }
    }

    private func chip(_ item: BezelSwitcherModel.Item) -> some View {
        let isSelected = model.selection.id == item.id
        let button = Button {
            if item.group == .more {
                onMore()
            } else {
                #if os(tvOS)
                // Focus already chose it; Select keeps it.
                model.select(id: item.id)
                onKeep()
                #else
                model.select(id: item.id)
                #endif
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol(item)).frame(width: 18)
                Text(name(item))
            }
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
        }
        #if os(tvOS)
        return button.focused($focusedItem, equals: item.id)
        #else
        return button
            .buttonStyle(.plain)
            .foregroundStyle(isSelected ? Color(uiColor: .systemBackground) : Color.primary)
            .background(isSelected ? Color.primary : Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        #endif
    }

    private func action(_ title: String, hint: String?, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            if showsControllerHints, let hint {
                Label(title, systemImage: hint)
            } else {
                Text(title)
            }
        }
        #if os(iOS)
        .fixedSize(horizontal: false, vertical: true)
        #endif
        .buttonStyle(.bordered)
    }
}

/// What the switcher needs from the game being played. The app's emulator screen conforms,
/// or a small adapter beside it.
@MainActor
public protocol BezelSwitcherSession: AnyObject {
    /// The app's key for the running game (the key `BezelSettingsStore.pinnedBezels` uses);
    /// `nil` hides "this game only".
    var bezelGameID: String? { get }
    var bezelSystemID: String? { get }
    /// The game's system was played on a TV or monitor, not on a screen of its own.
    var bezelSystemSuitsTV: Bool { get }
    /// A TV the player chose could show right now. The strip closes itself when
    /// the current layout no longer allows a bezel.
    var canShowBezel: Bool { get }
    /// The TV being previewed is still loading.
    var isBezelLoading: Bool { get }
    /// The choice being tried. The app reads it ahead of the stored choices
    /// (`BezelChoice.resolve`) and redraws the paused game when it is set; `nil` ends the preview.
    var bezelPreview: BezelPreview? { get set }
}

/// The switcher as the pause menu shows it: builds the list for the running game, previews
/// the selection on the game behind it, and saves on Apply. Nothing is saved while browsing.
public struct BezelSwitcherHost: View {
    let session: any BezelSwitcherSession
    /// The pause menu's controller input on iOS; tvOS moves focus instead.
    let commands: AnyPublisher<BezelNavigationCommand, Never>?
    /// Name the controller's buttons beside the actions.
    let showsControllerHints: Bool
    let supportsRoomLight: Bool
    /// Where the player sits in front of a built-in TV, read and written through the app's
    /// own setting; `nil` hides the Seat button. A new seat shows on the game at once, and
    /// Cancel puts back the one the strip opened with.
    let seat: Binding<TVBezelSeat>?
    /// The seat before the strip first changed it; `nil` while it has not. Taken at the first
    /// change, not when the view is made, so it is right whenever the binding arrives.
    @State private var openingSeat: TVBezelSeat?
    /// The strip is done (kept or cancelled): go back to the pause menu.
    let onClose: () -> Void
    /// Open the bezel library in the strip's place.
    let onMore: () -> Void

    @State private var model: BezelSwitcherModel
    @State private var isLoading = false
    @State private var effects: BezelEffectDraft
    @State private var processing: BezelProcessingStatus?
    private var provider: (any BezelProcessingProvider)? { session as? any BezelProcessingProvider }
    /// Apply, Cancel or Library has run. The strip stays on screen for a moment after that, and
    /// nothing may preview or close again in it.
    @State private var isClosed = false

    /// Preview single taps immediately, but wait for repeated pad/focus moves to settle.
    @State private var previousChoice: (id: String, time: ContinuousClock.Instant)?
    /// How often the loading mark and the "can a TV still show" check are refreshed.
    private static let pollInterval: TimeInterval = 0.25

    private var settings: any BezelSettingsStore { BezelEnvironment.current.settings }

    @MainActor
    public init(session: any BezelSwitcherSession, commands: AnyPublisher<BezelNavigationCommand, Never>?,
                showsControllerHints: Bool, supportsRoomLight: Bool = true,
                seat: Binding<TVBezelSeat>? = nil,
                onClose: @escaping () -> Void, onMore: @escaping () -> Void) {
        self.session = session
        let provider = session as? any BezelProcessingProvider
        _effects = State(initialValue: BezelEffectDraft(provider?.disabledBezelEffects ?? []))
        _processing = State(initialValue: provider?.bezelProcessingStatus)
        self.seat = seat
        self.commands = commands
        self.showsControllerHints = showsControllerHints
        self.supportsRoomLight = supportsRoomLight
        self.onClose = onClose
        self.onMore = onMore
        let settings = BezelEnvironment.current.settings
        let pinned = settings.pinnedBezel(forGame: session.bezelGameID)
        _model = State(initialValue: BezelSwitcherModel(
            builtIn: TVBezelCatalog.bundled.map(\.id),
            shaderPresets: TVBezelCatalog.shaderPresets.map(\.id),
            yours: TVBezelLibrary.shared.listed.map(\.id),
            current: pinned ?? settings.chosenBezel,
            gameHasPin: pinned != nil,
            lightsRoom: TVBezelRoomLight.isOn))
    }

    private struct PreviewKey: Equatable {
        let id: String
        let lightsRoom: Bool
        let disabled: Set<BezelEffect>
    }

    public var body: some View {
        BezelSwitcherStrip(model: $model,
                           name: name,
                           isLoading: isLoading,
                           showsThisGameOnly: session.bezelGameID != nil,
                           showsControllerHints: commands != nil && showsControllerHints,
                           supportsRoomLight: supportsRoomLight,
                           seat: trackedSeat,
                           processing: processing, disabled: $effects.disabled,
                           onKeep: keep,
                           onCancel: cancel,
                           onMore: more)
            .task(id: PreviewKey(id: model.selection.id, lightsRoom: model.lightsRoom, disabled: effects.disabled)) {
                guard !isClosed, model.selection.group != .more else { return }
                let now = ContinuousClock.now
                let previous = previousChoice
                previousChoice = (model.selection.id, now)
                if let previous, previous.id != model.selection.id, previous.time.duration(to: now) < .milliseconds(150) {
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                }
                guard !Task.isCancelled, !isClosed else { return }
                var preview = BezelPreview(choice: model.selection.id, lightsRoom: model.lightsRoom)
                if provider != nil { preview.disabledEffects = effects.disabled }
                session.bezelPreview = preview
                isLoading = session.isBezelLoading
                processing = provider?.bezelProcessingStatus
            }
            .onReceive(Timer.publish(every: Self.pollInterval, on: .main, in: .common).autoconnect()) { _ in
                // The current layout no longer supports a TV.
                guard session.canShowBezel else { return cancel() }
                isLoading = session.isBezelLoading
                let status = provider?.bezelProcessingStatus
                if processing != status { processing = status }
            }
            .onReceive(commands ?? Empty().eraseToAnyPublisher()) { handle($0) }
    }

    /// The app's seat, remembering what it was before the strip's first change to it.
    private var trackedSeat: Binding<TVBezelSeat>? {
        guard let seat else { return nil }
        return Binding(get: { seat.wrappedValue }, set: { newValue in
            if openingSeat == nil { openingSeat = seat.wrappedValue }
            seat.wrappedValue = newValue
        })
    }

    private func name(_ item: BezelSwitcherModel.Item) -> String {
        switch item.id {
        case ExternalDisplayBezelRules.noBezelID:
            return String(localized: "Off")
        case ExternalDisplayBezelRules.automaticBezelID:
            let automatic = TVBezelCatalog.resolve(chosen: item.id,
                                                   matchesSystem: settings.matchesSystem,
                                                   systemID: session.bezelSystemID,
                                                   systemSuitsTV: session.bezelSystemSuitsTV)
            if let bezel = automatic.bezel {
                return String(localized: "Automatic · \(bezel.name)")
            }
            if automatic.resolution.outcome == .noneForSystem {
                return String(localized: "Automatic · none for this system")
            }
            return String(localized: "Automatic · no TV available")
        case BezelSwitcherModel.moreID:
            return String(localized: "Library")
        default:
            return TVBezelCatalog.bezel(id: item.id)?.name ?? item.id
        }
    }

    /// Inside the strip the pad's buttons mean the strip's actions: one face button is room
    /// light and another "this game only", and the shoulder buttons jump between groups.
    private func handle(_ command: BezelNavigationCommand) {
        switch command {
        case .left: model.step(-1)
        case .right: model.step(1)
        case .previousGroup: model.jumpGroup(-1)
        case .nextGroup: model.jumpGroup(1)
        case .activate: keep()
        case .back: cancel()
        case .toggleRoomLight:
            if supportsRoomLight { model.lightsRoom.toggle() }
        case .toggleThisGameOnly:
            if session.bezelGameID != nil { model.thisGameOnly.toggle() }
        case .up, .down: break
        }
    }

    private func keep() {
        guard !isClosed else { return }
        let gameID = session.bezelGameID
        let (systemID, suitsTV, settings) = (session.bezelSystemID, session.bezelSystemSuitsTV, settings)
        let commit = model.commit(gameHasPin: settings.pinnedBezel(forGame: gameID) != nil) { choice in
            BezelChoice.shownBezelID(ifChosen: choice, gameID: gameID, systemID: systemID, systemSuitsTV: suitsTV,
                                     settings: settings)
        }
        // More always leaves the preview without committing any settings.
        guard let commit else { return more() }
        isClosed = true
        if let provider {
            let latest = provider.disabledBezelEffects
            let merged = effects.merging(into: latest)
            if merged != latest { provider.disabledBezelEffects = merged }
        }
        if let chosen = commit.chosen { settings.chosenBezel = chosen }
        if let gameID { BezelChoice.apply(commit.pin, toGame: gameID, settings: settings) }
        // Only a change is stored: an untouched setting keeps going by the device.
        if supportsRoomLight, commit.lightsRoom != TVBezelRoomLight.isOn { TVBezelRoomLight.set(commit.lightsRoom) }
        session.bezelPreview = nil
        onClose()
    }

    private func cancel() {
        guard !isClosed else { return }
        isClosed = true
        if let seat, let openingSeat, seat.wrappedValue != openingSeat { seat.wrappedValue = openingSeat }
        session.bezelPreview = nil
        onClose()
    }

    private func more() {
        guard !isClosed else { return }
        isClosed = true
        session.bezelPreview = nil
        onMore()
    }
}
#endif
