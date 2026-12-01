#if canImport(UIKit)
import SkinKitCore
import UIKit

@MainActor
enum SkinSelectionTraits {
    static var devices: [DeltaSkinDevice] {
        #if os(visionOS)
        return DeltaSkinDevice.selectionDevices(native: .ipad)
        #elseif os(tvOS)
        return [.ipad]
        #else
        return [UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone]
        #endif
    }

    static func match(_ skin: any DeltaSkinProtocol, orientation: DeltaSkinOrientation) -> DeltaSkinTraits? {
        for device in devices {
            for display in [DeltaSkinDisplayType.standard, .edgeToEdge] {
                let traits = DeltaSkinTraits(device: device, displayType: display, orientation: orientation)
                if skin.supports(traits) { return traits }
            }
        }
        return nil
    }
}
#endif
