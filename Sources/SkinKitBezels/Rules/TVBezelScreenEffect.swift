/// Selects the effect applied to the game picture before it is composited with the bezel.
/// A host can persist the raw value and use `nil` when no choice has been made.
@frozen public enum TVBezelScreenEffect: String, Codable, CaseIterable, Sendable {
    /// Use the raw game frame, with flat glass.
    case none
    /// Use the TV's suggested tube look, when provided, and its original glass.
    case builtin
    /// Use the host's already-filtered frame, with flat glass.
    case passthrough
}

/// What the host should feed into the bezel. The host owns its Metal or slang renderer.
@frozen public enum TVBezelScreenInput: Equatable, Sendable {
    /// Follow the host's existing automatic filter selection.
    case legacy
    /// Supply the raw game frame.
    case unfiltered
    /// Apply this tube look once. Supply the raw frame if the host cannot run the look.
    case builtin(TVBezel.Look)
    /// Supply the host-filtered frame without applying the bezel's suggested look.
    case hostFiltered
}

public extension TVBezel {
    /// Resolves the picture input for either a shader scene or the plain artwork path.
    /// For a standalone preset's built-in look, the host supplies raw video and the
    /// scene preset applies the look.
    func screenInput(for screenEffect: TVBezelScreenEffect) -> TVBezelScreenInput {
        switch screenEffect {
        case .none: return .unfiltered
        case .builtin: return look.map(TVBezelScreenInput.builtin) ?? .unfiltered
        case .passthrough: return .hostFiltered
        }
    }
}
