# Interface controls

The app keeps its saved interface style and its control preference separately. Switching to Classic restores the native app UI and keeps the preference for the next styled theme. Neither preference changes the controller skin or the game's bezel.

| Custom Controls | Colors, typography and backgrounds | Pause widgets | Other integrated widgets |
| --- | --- | --- | --- |
| General styling | Yes | Standard | Standard |
| Pause menu only | Yes | Custom | Standard |
| App-wide widgets | Yes | Custom | Custom |

Existing installations start with Pause menu only. A missing or unknown value also resolves to this mode. Store the raw value of `ConsoleWidgetScope` in the app's defaults under `ConsoleWidgetScope.defaultsKey`. Leave the existing style key alone.

## Integrating a SwiftUI screen

1. Call `.consoleAppWidgets(deck)` at the same view root that supplies the SkinKit theme. Pass nil for Classic or when the host feature flag is off. Apply the same modifier to separately hosted windows.
2. Keep the original style binding for style selection. Use `scope.usesPauseWidgets` when choosing between the host's standard pause layout and its console layout.
3. For library cards, row containers and compact choices, decorate the host label with `.consoleWidget(.card)`, `.consoleWidget(.row)` or `.consoleWidget(.choice)`. Each leaves standard controls unchanged when the environment has no app console style.
4. Read `@Environment(\.appConsoleStyle)` for a replacement control. If present, use the shared switch, search field, picker or console housing. Otherwise use the host's existing control. Keep bindings, accessibility actions, controller navigation, disabled states and destructive confirmations on the host.

The scope does not replace system sheets, OS alerts, platform keyboards, third-party views or arbitrary UIKit controls. New screens need to use the shared components. A new theme can reuse the existing component roles without adding a new app setting.

## Verification

Check a styled theme in each mode. Change the scope while the settings screen is open, switch to Classic and back, then relaunch. Verify selection and scrolling, long presses and controller focus. Check narrow portrait screens, landscape and large text. For switches backed by non-publishing emulator preferences, retain the host's immediate visual feedback.
