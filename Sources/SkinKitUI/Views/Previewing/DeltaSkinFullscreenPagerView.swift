#if canImport(UIKit)
import SkinKitCore
import SkinKitManager
import SkinCatalogKit
import SwiftUI

/// Wrapper view for fullscreen controller display that supports paging between skins
public struct DeltaSkinFullscreenPagerView: View {
    let skins: [any DeltaSkinRenderable]
    let initialTraits: DeltaSkinTraits
    let screenAspectRatio: CGFloat?

    @Environment(\.dismiss) private var dismiss
    @State private var currentPage: Int = 0
    @State private var currentTraits: DeltaSkinTraits
    @State private var showDebugOverlay = false
    @State private var showHitTestOverlay = false
    @State private var selectedFilters: Set<TestPatternEffect> = []
    @State private var showControls = true
    /// Shared by the pages, kept and observed, so a skin's `toggleAltRepresentations` button switches layouts.
    /// Reset when the page changes.
    @StateObject private var inputHandler: DeltaSkinPreviewInputHandler
    @GestureState private var dragOffset: CGFloat = 0

    public init(
        skins: [any DeltaSkinRenderable],
        traits: DeltaSkinTraits,
        screenAspectRatio: CGFloat? = nil
    ) {
        self.skins = skins
        self.initialTraits = traits
        self.screenAspectRatio = screenAspectRatio

        let handler = DeltaSkinPreviewInputHandler()
        handler.usesAltRepresentations = traits.usesAltRepresentations
        _inputHandler = StateObject(wrappedValue: handler)
        _currentTraits = State(initialValue: skins.first.flatMap { Self.supportedTraits(for: $0, preferred: traits) } ?? traits)
    }

    private static func supportedTraits(for skin: any DeltaSkinRenderable, preferred: DeltaSkinTraits) -> DeltaSkinTraits? {
        if skin.supports(preferred) { return preferred }
        let devices = DeltaSkinDevice.selectionDevices(native: preferred.device)
        let orientations = [preferred.orientation] + DeltaSkinOrientation.allCases.filter { $0 != preferred.orientation }
        let displays = [preferred.displayType] + DeltaSkinDisplayType.allCases.filter { $0 != preferred.displayType }
        for orientation in orientations {
            for device in devices {
                for display in displays {
                    let traits = layoutTraits(from: preferred, device: device, display: display, orientation: orientation)
                    if skin.supports(traits) { return traits }
                }
            }
        }
        return nil
    }

    private static func layoutTraits(
        from traits: DeltaSkinTraits,
        device: DeltaSkinDevice,
        display: DeltaSkinDisplayType,
        orientation: DeltaSkinOrientation
    ) -> DeltaSkinTraits {
        DeltaSkinTraits(
            device: device,
            displayType: display,
            orientation: orientation,
            iPadModel: device == .ipad ? traits.iPadModel : nil,
            externalDisplay: traits.externalDisplay,
            gameIdentifiers: traits.gameIdentifiers,
            usesAltRepresentations: traits.usesAltRepresentations
        )
    }

    private func updateTraitsForCurrentOrientation(windowSize: CGSize) {
        guard skins.indices.contains(currentPage) else { return }
        let currentSkin = skins[currentPage]
        #if os(tvOS)
        let desiredOrientation: DeltaSkinOrientation = .landscape
        #else
        guard windowSize.width > 0, windowSize.height > 0 else { return }
        let desiredOrientation: DeltaSkinOrientation = windowSize.width >= windowSize.height ? .landscape : .portrait
        #endif

        let preferred = Self.layoutTraits(
            from: initialTraits.withAltRepresentations(inputHandler.usesAltRepresentations),
            device: initialTraits.device,
            display: currentTraits.displayType,
            orientation: desiredOrientation
        )
        if let traits = Self.supportedTraits(for: currentSkin, preferred: preferred), currentTraits != traits {
            currentTraits = traits
        }
    }

    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                skinPagerView(geometry: geometry)
                if showControls {
                    controlBar(geometry: geometry)
                }
            }
            .onChange(of: currentPage) { _, _ in
                inputHandler.usesAltRepresentations = initialTraits.usesAltRepresentations
                updateTraitsForCurrentOrientation(windowSize: geometry.size)
            }
            .onChange(of: geometry.size, initial: true) { _, size in
                updateTraitsForCurrentOrientation(windowSize: size)
            }
            .overlay(alignment: .bottom) {
                // The current page's themes. Choosing one redraws that page's `DeltaSkinView` in place.
                if showControls, !currentSkin.availableThemes.isEmpty {
                    DeltaSkinThemePickerView(skin: currentSkin)
                        .id(currentSkin.identifier)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                        .padding(.horizontal)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 24))
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func skinPagerView(geometry: GeometryProxy) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<skins.count, id: \.self) { index in
                DeltaSkinView(
                    skin: skins[index],
                    traits: currentTraits.withAltRepresentations(index == currentPage && inputHandler.usesAltRepresentations),
                    filters: selectedFilters,
                    showDebugOverlay: showDebugOverlay,
                    showHitTestOverlay: showHitTestOverlay,
                    screenAspectRatio: nil,
                    isInEmulator: false,
                    inputHandler: inputHandler
                )
                .id("\(index)-\(currentTraits.orientation)")
                .frame(width: geometry.size.width)
            }
        }
        .offset(x: -CGFloat(currentPage) * geometry.size.width + dragOffset)
        #if !os(tvOS)
        .gesture(pagingGesture(geometry: geometry))
        #endif
        .onTapGesture {
            withAnimation {
                showControls.toggle()
            }
        }
    }

    @ViewBuilder
    private func controlBar(geometry: GeometryProxy) -> some View {
        HStack(spacing: 20) {
            // Main controls group
            HStack(spacing: 16) {
                // Display type button
                Button {
                    withAnimation {
                        cycleDisplayType()
                    }
                } label: {
                    Image(systemName: displayIcon(for: currentTraits.displayType))
                        .symbolVariant(supportedDisplayTypes.count > 1 ? .circle.fill : .circle)
                }
                .disabled(supportedDisplayTypes.count <= 1)

                filtersMenu
                debugButtons
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            )

            Spacer()

            // Close button
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, max(geometry.safeAreaInsets.top, 44))  // Status bar padding
        .padding(.horizontal)
    }

    @ViewBuilder
    private var filtersMenu: some View {
        if #available(tvOS 17.0, *) {
            Menu {
                ForEach(TestPatternEffect.allCases, id: \.self) { effect in
                    Toggle(effect.displayName, isOn: effectBinding(for: effect))
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .symbolVariant(selectedFilters.isEmpty ? .none : .fill)
            }
        } else {
            // Fallback on earlier versions
        }
    }

    @ViewBuilder
    private var debugButtons: some View {
        // Debug overlay
        Button {
            showDebugOverlay.toggle()
        } label: {
            Image(systemName: showDebugOverlay ? "viewfinder.circle.fill" : "viewfinder.circle")
        }

        // Hit test overlay
        Button {
            showHitTestOverlay.toggle()
        } label: {
            Image(systemName: showHitTestOverlay ? "square.grid.2x2.fill" : "square.grid.2x2")
        }
    }

    #if !os(tvOS)
    private func pagingGesture(geometry: GeometryProxy) -> some Gesture {
        DragGesture()
            .updating($dragOffset) { value, state, _ in
                state = value.translation.width
            }
            .onEnded { value in
                let threshold = geometry.size.width * 0.5
                var newPage = currentPage

                if abs(value.translation.width) > threshold {
                    newPage = value.translation.width > 0 ? currentPage - 1 : currentPage + 1
                }

                newPage = min(max(0, newPage), skins.count - 1)

                withAnimation {
                    currentPage = newPage
                }
            }
    }
    #endif

    private var currentSkin: any DeltaSkinRenderable {
        skins[currentPage]
    }

    private var supportedDisplayTypes: [DeltaSkinDisplayType] {
        DeltaSkinDisplayType.allCases.filter { type in
            let testTraits = Self.layoutTraits(
                from: currentTraits.withAltRepresentations(inputHandler.usesAltRepresentations),
                device: currentTraits.device,
                display: type,
                orientation: currentTraits.orientation
            )
            return currentSkin.supports(testTraits)
        }
    }

    private func cycleDisplayType() {
        guard !supportedDisplayTypes.isEmpty else { return }

        // Find current index
        let currentIndex = supportedDisplayTypes.firstIndex(of: currentTraits.displayType) ?? 0

        // Get next supported display type
        let nextIndex = (currentIndex + 1) % supportedDisplayTypes.count
        let nextType = supportedDisplayTypes[nextIndex]

        // Update traits
        currentTraits = Self.layoutTraits(
            from: currentTraits.withAltRepresentations(inputHandler.usesAltRepresentations),
            device: currentTraits.device,
            display: nextType,
            orientation: currentTraits.orientation
        )
    }

    private func displayIcon(for type: DeltaSkinDisplayType) -> String {
        switch type {
        case .standard: return "rectangle"
        case .edgeToEdge: return "rectangle.inset.bottomright.filled"
        case .splitView: return "rectangle.split.2x1"
        case .stageManager: return "rectangle.split.3x1"
        case .externalDisplay: return "rectangle.connected.to.line.below"
        }
    }

    private func effectBinding(for effect: TestPatternEffect) -> Binding<Bool> {
        Binding(
            get: { selectedFilters.contains(effect) },
            set: { isEnabled in
                if isEnabled {
                    selectedFilters.insert(effect)
                } else {
                    selectedFilters.remove(effect)
                }
            }
        )
    }
}
#endif
