import Foundation

/// Independent switches the active backend can actually honor. A combined CRT
/// preset should offer screenEffects alone unless it exposes individual passes.
public enum BezelEffect: String, CaseIterable, Sendable {
    case reflections, screenEffects, scanlines, lcd, blur, bloom
}

public struct BezelProcessingStatus: Equatable, Sendable {
    public enum Renderer: Sendable { case metal, builtIn, none }
    public let renderer: Renderer
    /// Capabilities that can be toggled right now. A renderer with every pass
    /// bypassed may still allow those passes to be switched back on.
    public let supported: Set<BezelEffect>
    public let active: Set<BezelEffect>
    public let preset: String?

    public init(renderer: Renderer, supported: Set<BezelEffect>, active: Set<BezelEffect>, preset: String? = nil) {
        self.renderer = renderer
        self.supported = supported
        self.active = renderer == .none ? [] : active.intersection(supported)
        self.preset = renderer == .none ? nil : preset
    }
}

/// Implement beside the shader library. Report the live renderer, including
/// fallbacks. Render the preview's disabled effects in preference to the saved
/// set and redraw the last frame when the preview changes. Keep alone writes.
@MainActor public protocol BezelProcessingProvider: AnyObject {
    var bezelProcessingStatus: BezelProcessingStatus { get }
    var disabledBezelEffects: Set<BezelEffect> { get set }
}

/// Storage is opt-in so older custom stores retain source compatibility.
public protocol BezelEffectSettings: BezelSettingsStore {
    var disabledBezelEffects: Set<BezelEffect> { get set }
}

public extension BezelProcessingProvider {
    var disabledBezelEffects: Set<BezelEffect> {
        get { (BezelEnvironment.current.settings as? any BezelEffectSettings)?.disabledBezelEffects ?? [] }
        set { (BezelEnvironment.current.settings as? any BezelEffectSettings)?.disabledBezelEffects = newValue }
    }
}

public extension TVBezelScene {
    /// Apply before installing the chain. The picture filter is host-owned.
    func applying(disabledEffects: Set<BezelEffect>) -> TVBezelScene {
        guard disabledEffects.contains(.reflections) else { return self }
        var parameters = values
        parameters["bz_ref_str"] = 0
        return TVBezelScene(key: key + "|noReflections", tubeRect: tubeRect, presetID: presetID,
                            values: parameters, borderPNG: borderPNG, canvas: canvas, screenInput: screenInput)
    }
}

/// Zero-strength controls exposed by supported slang presets. Match complete
/// parameter identifiers only. Leave other shaders and saved values alone.
public extension BezelEffect {
    init?(zeroStrengthParameter name: String) {
        switch name {
        case "SCANLINE_STRENGTH", "SCANLINE_STRENGTH_MIN", "SCANLINE_STRENGTH_MAX": self = .scanlines
        case "GRID_STRENGTH": self = .lcd
        case "BLURSCALEX": self = .blur
        case "bloomAmount", "BLOOM_STRENGTH", "GLOW_HALATION", "GLOW_DIFFUSION": self = .bloom
        default: return nil
        }
    }
}
