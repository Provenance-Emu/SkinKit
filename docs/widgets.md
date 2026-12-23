# SkinKitWidgetCore

The Foundation product describes in-app widget appearances for the
[Provenance design](https://github.com/Provenance-Emu/Provenance/pull/4065).
It ships as source with both package configurations. It has no view, input or app dependency.

~~~swift
import SkinKitWidgetCore

let style = try WidgetStyleDocument(id: "org.example.lagoon", name: "Lagoon") {
    Widget(.actionTile) {
        Face(.roundedRect(radius: 16))
        Fill(.token(.surface))
        Material(.gloss, intensity: 0.35)
        When(.focused) { Ring(.token(.focus), width: 3) }
    }
}
let bytes = try style.exportJSON()
let imported = try WidgetStyleDocument.importJSON(bytes)
let focused = imported.resolve(.actionTile, states: [.focused])
~~~


Use importJSON for raw UTF-8 documents. Its 64 KiB, depth 12 and duplicate-key
checks need the original bytes. Codable alone cannot see duplicate object keys.
Validate the decoded data against the schema matching its `format` field.
Use [v1](schema/widgets-1.schema.json) for base recipes,
[v2](schema/widgets-2.schema.json) for palettes and system designs, and
[v3](schema/widgets-3.schema.json) for named local fonts.
Export sorts keys and preserves symbolic colors. Empty states maps normalize away.

Resolution starts with standard/1 and overlays the authored role. For each active
state in selected, pressed, focused, disabled order, apply that state's standard
properties then the authored patch. Disabled or reduced motion forces zero travel.
The host supplies palette colors, contrast correction, a visible focus indicator,
native controls and all behavior. No rendering or callbacks are serialized.

Run `xcrun swift test --filter WidgetTests` for the shared fixture and invalid inputs.

## Rendering native controls

Add the SkinKitWidgets product. Its SwiftUI adapter uses the same public document
for compiled and imported styles. Install a theme on a view subtree and keep the
same view identity when switching. The default is Afterglow.

~~~swift
import SkinKitWidgets
import SwiftUI

struct Controls: View {
    @Binding var saveOnQuit: Bool
    let resume: () -> Void
    let controllerFocus: Bool

    var body: some View {
        VStack {
            Toggle("Save on quit", isOn: $saveOnQuit).toggleStyle(.skinKit)
            Button(action: resume) {
                Label("Resume", systemImage: "play.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.skinKit(.primaryButton, isFocused: controllerFocus))
        }
        .padding()
        .skinKitSurface(.panel)
        .environment(\.skinKitWidgetTheme, .bubble2000)
    }
}
~~~

Use WidgetTheme.afterglow, .workbench or .bubble2000, or initialize a theme
with a decoded WidgetStyleDocument and a token palette. Missing colors fall back
to the Afterglow palette. WidgetTheme.bubbleMonitorID is the optional pairing
key for the bundled Bubble 2000 monitor. Choosing a style never changes a bezel.

Apply skinKitSurface to existing labels, native field and slider containers,
panels and badges. The host owns layout, minimum target size, keyboard handling,
actual game inputs, focus traversal and persistence. Supply an explicit focus
signal for custom controller navigation. Standard SwiftUI focus and enabled
state are also read from the environment. Distinguish selection with a check
or value in the label in addition to the style's color.

The adapter composites fills over the palette surface and checks text and focus
contrast against that backing. It uses tiny shared grayscale tiles for static
grain, draws highlights and scan lines in SwiftUI, and keeps labels live.
Increased contrast and Reduce Transparency remove decorative finishes.
Reduce Motion suppresses press travel.

### Standalone playground

On macOS 14 or newer, open [the example package](../Examples/WidgetPlayground/Package.swift)
in Xcode or run the following from the SkinKit checkout.

~~~sh
xcrun swift run --package-path Examples/WidgetPlayground WidgetPlayground
~~~

Switch among all fourteen presets while editing fields. Save captures the sample
volume and enables Load. Try the focus override, speed, the low-pass filter
and its dependent level, and an invalid preset URL. The monitor uses actual
catalog artwork and an illustrative game screen. Session values are local,
no URL is fetched and no emulator is loaded. The example package stays outside
the products distributed to apps.

### Console pause styles

The seven presets are Afterglow, Walnut 76, Workbench, Studio RGB, Atomic
Violet, Aqua GT and Bubble 2000. Classic belongs to the host app. Pass its
stored preference to `ConsoleStylePicker(selection:)` as a string binding.
Use `ConsoleStyle.preference` for persisted values, including mixed-case
names such as `studioRGB`. Restore them with `ConsoleStyle(preference:)`.
Classic and unknown strings return nil so the host can show its own menu.
Keep the picker accessible in Classic so users
can opt in without leaving the pause menu.

Use `ConsoleStyle(theme)` to select a built-in panel. A nil result leaves
the host layout in control. Give the panel a `.consolePanel(style)` background
and place `ConsoleBelt(style, name: appName)` above the game title. Render
`ConsoleTile` inside existing buttons to preserve actions, hit testing and
controller focus. Use the save, tab, quit and resume roles for their respective
rows. When `style.list` is true, use a single column for the action grid.
Keep the controller navigation model in sync with the visible column count.

Install `style.theme` in the `skinKitWidgetTheme` environment for controls
that use `.toggleStyle(.skinKit)` or `.buttonStyle(.skinKit(...))`.
Hosts with custom tile layouts can apply `.consoleIcon(symbol, theme: theme,
diameter: 28)` directly to a symbol and place `ConsoleTrim(theme)` beside the
title. ConsoleTile already draws its own icon treatment.

### Desktop collection and appearance variants

The additional built-ins use the preference keys `woodgrain`, `win31`, `win98`,
`starship`, `aqua`, `nextstep` and `platinum`. Aqua Desktop and Aqua GT have
separate keys. None changes a user's existing selection.

A document with palettes or a system font uses `skinkit.widgets/2`. Keep the
original v1 file available for older apps. V1 readers reject unknown keys.
The base recipes remain complete and work without overrides.

~~~json
{
  "format": "skinkit.widgets/2",
  "base": "standard/1",
  "id": "org.example.desk",
  "name": "Desk",
  "appearance": {
    "light": {"surface": "#F0F0EB", "text": "#101018"},
    "dark": {"surface": "#19191C", "text": "#FFFFFF"},
    "font": "monospaced"
  },
  "widgets": {"actionTile": {"fill": "$surface", "ink": "$text"}}
}
~~~

Each optional appearance palette overrides only its listed tokens. Values
are sRGB hex colors. Literal colors in recipes stay fixed. SwiftUI widget
surfaces follow the local color scheme before state and contrast resolution.
For custom controls, call `theme.resolved(for: colorScheme)` on the original
theme each time the scheme changes. All 14 built-in console styles have both palettes. Housing, key faces and
labels follow the local scheme. Signature title bars retain their original finishes. The optional `font` selects system, rounded, monospaced or serif.
The host retains sizing, weight and accessibility scaling. An omitted font
inherits the host design. Font files and network URLs are outside this format.

### Optional local fonts

Use `skinkit.widgets/3` when requesting a named face. The appearance object
can include the same light and dark overrides as version 2.

~~~json
"appearance": {
  "fontName": "ExampleDisplay-Semibold",
  "font": "rounded"
}
~~~

`fontName` is an exact PostScript name, 1–63 ASCII characters beginning
with a letter or digit. Subsequent characters may also include hyphens,
underscores and periods. Only faces registered locally by the OS or app
are eligible. Register the face before constructing the theme. If a face is
registered later, rebuild the theme from the original document and palette
and inject it again to refresh the cached lookup. No downloads, paths or embedded font data are supported.
If the face cannot be resolved, use the `font` system family, then the
host design if absent. For v2 readers omit `fontName` and change the
format back to `skinkit.widgets/2`. V1 has no appearance object.

Inject the theme at the view boundary with
`.environment(\.skinKitWidgetTheme, theme)`. Keep actions and bindings on
native controls. Use `.skinKitSurface` for inherited body typography or
`theme.widgetFont(size:weight:design:)` with an already scaled size for
custom labels. A registered face supplies the default body font for otherwise unstyled
labels. Explicit child fonts and inherited host fonts retain their size and
weight. Call the sized helper to use the named face for a specific text role.
