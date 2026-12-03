import Foundation

/// The standard parts library, `parts.std@2.0` (section 3.9): the controller vocabulary the three apps draw, as
/// parts a skin reaches with `"use": "std.faceButton"`.
///
/// The parts are JSON in `Resources/parts/std.json`, the same file the TypeScript port vendors, so both readers
/// expand them identically. They contain no `$token` references (a skin's token table is not theirs): colours and
/// lengths are parameters with literal defaults, and a skin themes a part by passing its own tokens as arguments:
/// `{"use": "std.faceButton", "id": "a", "with": {"input": "a", "label": "A", "top": "$aTop", "bottom": "$aBottom"}}`.
///
/// | Part | Control | Parameters (besides the defaults noted) |
/// |---|---|---|
/// | `std.faceButton` | button, ellipse body | `input`, `label`, `top`, `bottom`, `glow`, `labelColor`, `shape` |
/// | `std.kidneyButton` | button, kidney body | as `std.faceButton` |
/// | `std.pill` | button, capsule body | as `std.faceButton` |
/// | `std.triggerBar` | trigger (or button), tapered bar | `input`, `label`, `kind`, `taper`, `top`, `bottom`, `labelColor` |
/// | `std.dpad` | dpad, cross with lit arrows | `up`, `down`, `left`, `right`, `top`, `bottom`, `glow`, `arrowColor` |
/// | `std.stick` | thumbstick, dished base, octagonal gate, knob | `input`, `knob`, `top`, `bottom`, `glow` |
/// | `std.stickWithClick` | as `std.stick` plus `click` | `input`, `click`, `knob`, `top`, `bottom`, `glow` |
/// | `std.keypadKey` | button, rounded key | `input`, `label`, `color`, `labelColor`, `cornerRadius` |
/// | `std.vmu` (`parts.std@2.1`) | none: a memory unit's housing around an accessory screen | `source` (`vmu.p1`), `body`, `bodyShade`, `window`, `glass` (0 to 1, the glare over the screen; default 1), `buttons` (0 or 1: 1 draws the unit's keys as art, not controls; default 0) |
/// | `std.arcadeService` (`parts.std@2.2`) | three buttons on a cabinet's service plate (give it at least 64 pt of height so each button reaches 44 pt): `coin` (the `coin` input), `service` (`arcade.service`), `test` (`arcade.test`); each is present only while the app has its `input.arcade.*` | `coin` (`arcade.coin1`), `body`, `bodyShade`, `button`, `coinColor`, `labelColor` |
/// | `std.consoleSwitches` (`parts.std@2.3`) | an Atari-style console panel, a row of 52 pt wide keys and switches that keeps only the ones the app offers (2600: difficulty, TV type, Select, Reset; 7800: difficulty, Pause, Select, Reset; 5200: Start, Pause, Reset). Give it at least 56 pt of height. Switches `difficultyLeft`, `tvType`, `difficultyRight` (`console.difficulty.left`, `console.tvType`, `console.difficulty.right`) draw the position the app reports; keys `start`, `pause`, `select`, `reset` (`console.*`) | `body`, `bodyShade`, `lever`, `leverShade`, `button`, `labelColor` |
///
/// Inner nodes carry ids (`body`, `cross`, `arrow`), so each instance needs an `id`; they are scoped to it
/// (`a.body`). A skin may not define parts named `std.*`.
@frozen public enum Skin2StdParts {
    public static let featureName = "parts.std@2.0"
    public static let prefix = "std."
    /// The feature a skin lists when it uses a part added in 2.1. A reader that lacks it draws the baked skin.
    public static let featureName21 = "parts.std@2.1"
    /// The parts added in 2.1.
    public static let parts21: Set<String> = ["std.vmu"]
    /// The feature a skin lists when it uses a part added in 2.2. A reader that lacks it draws the baked skin.
    public static let featureName22 = "parts.std@2.2"
    /// The parts added in 2.2.
    public static let parts22: Set<String> = ["std.arcadeService"]
    /// The feature a skin lists when it uses a part added in 2.3. A reader that lacks it draws the baked skin.
    public static let featureName23 = "parts.std@2.3"
    /// The parts added in 2.3.
    public static let parts23: Set<String> = ["std.consoleSwitches"]

    /// Every standard part by name. Empty if the resource can't be read (a skin that uses one then fails to load
    /// with "no part named", and the app falls back to the baked classic skin).
    public static let library: [String: Skin2JSON] = {
        guard let url = Bundle.module.url(forResource: "std", withExtension: "json", subdirectory: "parts")
                ?? Bundle.module.url(forResource: "std", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? Skin2JSON.parse(data),
              let parts = root["parts"]?.objectValue else { return [:] }
        return parts
    }()

    public static var names: [String] { library.keys.sorted() }
}
