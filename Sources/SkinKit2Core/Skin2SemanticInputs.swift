import Foundation

/// Inputs that are not controller buttons: an arcade cabinet's coin slot, a console's reset switch, a memory
/// unit's own keys. They have dotted names from this closed registry, so a skin and an app agree on what each
/// one is. Controller buttons keep their classic names (`a`, `start`).
///
/// A control with a semantic input is present only while the app has the capability `input.<name>`
/// (`Skin2Capabilities.input`). Momentary inputs arrive at the app's sink as a press and a release under the
/// dotted name. Two-position inputs go on a `switch` control: a tap still arrives as a press and a release, the app
/// changes the setting, and the position the switch draws is the one the app reports (`Skin2Environment.switches`),
/// never the touch.
@frozen public enum Skin2SemanticInputs {
    @frozen public enum Kind: Sendable { case momentary, twoPosition }

    public struct Entry: Sendable {
        public let name: String
        public let kind: Kind
        /// English label, spoken by VoiceOver when the control has none of its own.
        public let label: String
        /// The format feature a skin lists in `requires` (or `optional`) to use the name.
        public let feature: String
        /// A two-position input's English position names: the `on` position (the app reports `true`) and the other.
        public let positions: (on: String, off: String)?

        init(name: String, kind: Kind, label: String, feature: String = Skin2SemanticInputs.feature,
             positions: (on: String, off: String)? = nil) {
            self.name = name; self.kind = kind; self.label = label; self.feature = feature; self.positions = positions
        }
    }

    /// The feature of the first registry rows.
    public static let feature = "inputs.semantic"
    /// The feature of the console keys added with the console switches (`console.pause`, `console.start`).
    public static let feature21 = "inputs.semantic@2.1"

    public static let all: [Entry] = [
        Entry(name: "arcade.coin1", kind: .momentary, label: "Coin 1"),
        Entry(name: "arcade.coin2", kind: .momentary, label: "Coin 2"),
        Entry(name: "arcade.service", kind: .momentary, label: "Service"),
        Entry(name: "arcade.test", kind: .momentary, label: "Test"),
        Entry(name: "console.reset", kind: .momentary, label: "Reset"),
        Entry(name: "console.select", kind: .momentary, label: "Select"),
        Entry(name: "console.pause", kind: .momentary, label: "Pause", feature: feature21),
        Entry(name: "console.start", kind: .momentary, label: "Start", feature: feature21),
        Entry(name: "console.difficulty.left", kind: .twoPosition, label: "Left Difficulty", positions: ("A", "B")),
        Entry(name: "console.difficulty.right", kind: .twoPosition, label: "Right Difficulty", positions: ("A", "B")),
        Entry(name: "console.tvType", kind: .twoPosition, label: "TV Type", positions: ("Color", "Black and White")),
        Entry(name: "vmu.a", kind: .momentary, label: "Memory Unit A"),
        Entry(name: "vmu.b", kind: .momentary, label: "Memory Unit B"),
        Entry(name: "vmu.mode", kind: .momentary, label: "Memory Unit Mode"),
        Entry(name: "vmu.sleep", kind: .momentary, label: "Memory Unit Sleep"),
        Entry(name: "vmu.up", kind: .momentary, label: "Memory Unit Up"),
        Entry(name: "vmu.down", kind: .momentary, label: "Memory Unit Down"),
        Entry(name: "vmu.left", kind: .momentary, label: "Memory Unit Left"),
        Entry(name: "vmu.right", kind: .momentary, label: "Memory Unit Right"),
    ]

    public static func entry(_ name: String) -> Entry? { all.first { $0.name == name } }

    /// A dotted name is a semantic input; classic input names have no dot.
    public static func isSemantic(_ input: String) -> Bool { input.contains(".") }
}

extension Skin2Node {
    /// The semantic inputs a control sends.
    public var semanticInputs: [String] { type == .control ? inputNames.filter(Skin2SemanticInputs.isSemantic) : [] }
}
