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
The [schema](schema/widgets-1.schema.json) describes the decoded data.
Export sorts keys and preserves symbolic colors. Empty states maps normalize away.

Resolution starts with standard/1 and overlays the authored role. For each active
state in selected, pressed, focused, disabled order, apply that state's standard
properties then the authored patch. Disabled or reduced motion forces zero travel.
The host supplies palette colors, contrast correction, a visible focus indicator,
native controls and all behavior. No rendering or callbacks are serialized.

Run `xcrun swift test --filter WidgetTests` for the shared fixture and invalid inputs.
