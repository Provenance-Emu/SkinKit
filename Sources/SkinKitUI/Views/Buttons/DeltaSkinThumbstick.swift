#if canImport(UIKit)
import SkinKitCore
import SkinKitManager
import SkinCatalogKit
import SwiftUI
import AudioToolbox

struct DeltaSkinThumbstick: View {
    let frame: CGRect
    let thumbstickImage: UIImage
    let thumbstickSize: CGSize
    let mappingSize: CGSize
    let buttonId: String
    let inputHandler: any DeltaSkinInputHandling

    @State private var dragOffset: CGSize = .zero
    @GestureState private var isDragging = false

    private let maxDistance: CGFloat = 20  // Maximum distance thumbstick can move

    @State private var lastHapticDistance: CGFloat = 0
    private let hapticDistanceThreshold: CGFloat = 5  // Minimum movement distance for new haptic

    private func generateHapticFeedback(distance: CGFloat, isEdge: Bool = false) {
        // Only trigger if we've moved significantly from last haptic position
        let distanceDelta = abs(distance - lastHapticDistance)
        guard distanceDelta >= hapticDistanceThreshold else { return }

        #if !os(tvOS) && !os(visionOS)
        // The app's scaled haptics preference (`scaledHapticIntensity`), when it supplies one, gates and
        // scales these; without it they play at their fixed intensity.
        let scaled = DeltaSkinInteractionSettings.current.scaledHapticIntensity
        if isEdge {
            if let intensity = scaled.map({ $0(0.7) }) ?? 0.7 {
                SkinHapticPlayer.impact(.medium, intensity: CGFloat(intensity))
            }
        } else {
            // Softer feedback during normal movement
            let base = Double(min(distance/maxDistance * 0.5, 0.5))
            if let intensity = scaled.map({ $0(base) }) ?? base {
                SkinHapticPlayer.impact(.soft, intensity: CGFloat(intensity))
            }
        }
        #endif
        lastHapticDistance = distance
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(
                geometry.size.width / mappingSize.width,
                geometry.size.height / mappingSize.height
            )

            let scaledSkinWidth = mappingSize.width * scale
            let scaledSkinHeight = mappingSize.height * scale
            let xOffset = (geometry.size.width - scaledSkinWidth) / 2

            // Use same coordinate system as hit test
            let hasScreenPosition = true // Since this is for effects, we want centered
            let yOffset: CGFloat = hasScreenPosition ?
                ((geometry.size.height - scaledSkinHeight) / 2) :
                (geometry.size.height - scaledSkinHeight)

            let scaledFrame = CGRect(
                x: frame.minX * scale + xOffset,
                y: yOffset + (frame.minY * scale),
                width: frame.width * scale,
                height: frame.height * scale
            )

            ZStack {
                // Base position (optional - might be part of main skin image)
                Circle()
                    .stroke(.gray.opacity(0.3))
                    .frame(width: scaledFrame.width, height: scaledFrame.height)

                // Movable thumbstick
                Image(uiImage: thumbstickImage)
                    .resizable()
                    .frame(width: scaledFrame.width, height: scaledFrame.height)
                    .offset(dragOffset)
                #if !os(tvOS)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let delta = CGSize(
                                    width: value.translation.width,
                                    height: value.translation.height
                                )

                                let distance = sqrt(pow(delta.width, 2) + pow(delta.height, 2))
                                if distance > maxDistance {
                                    let scale = maxDistance / distance
                                    dragOffset = CGSize(
                                        width: delta.width * scale,
                                        height: delta.height * scale
                                    )
                                    generateHapticFeedback(distance: distance, isEdge: true)
                                } else {
                                    dragOffset = delta
                                    generateHapticFeedback(distance: distance)
                                }

                                // Calculate normalized joystick values (-1 to 1)
                                let normalizedX = Float(dragOffset.width / maxDistance)
                                let normalizedY = Float(-dragOffset.height / maxDistance) // Invert Y for screen coordinates

                                // Forward to input handler
                                inputHandler.analogStickMoved(buttonId, x: normalizedX, y: normalizedY)
                            }
                            .onEnded { _ in
                                withAnimation(.spring()) {
                                    dragOffset = .zero
                                }
                                // Play springy release sound with centered pan if button sound is enabled
                                if DeltaSkinInteractionSettings.current.isButtonSoundEnabled(), let releaseSound = DeltaSkinView.buttonSounds["thumbstick_release"] {
                                    AudioEngine.shared.playSound(buffer: releaseSound, pan: 0)
                                }

                                // Reset joystick to center
                                inputHandler.analogStickMoved(buttonId, x: 0, y: 0)
                            }
                    )
                #endif
            }
            .position(x: scaledFrame.midX, y: scaledFrame.midY)
            .onAppear {
                #if !os(tvOS) && !os(visionOS)
                // Mirrors `generateHapticFeedback`: without the app's scaled preference the stick always
                // plays; with it, at the edge (0.7) or a drag (up to 0.5) when that preference allows.
                let scaled = DeltaSkinInteractionSettings.current.scaledHapticIntensity
                if scaled.map({ $0(0.7) != nil || $0(0.5) != nil }) ?? true {
                    SkinHapticPlayer.warmUp([.soft, .medium])
                }
                #endif
            }
        }
    }
}
#endif
