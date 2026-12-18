# Dvsk technical decisions

Newest first. Each entry: date, decision, why, alternatives. Product decisions are in `docs/product/decisions.md`.

## 2026-12-15 Single filter bar and local Stream Deck control

- **Decision:** the panel has one filter bar. It edits whichever phase `Schedule.filterPhase(at:)` selects (`nightWeight >= 0.5`, the same threshold the header and menu bar icon use for Night/Day), so the slider switches between the night and day filters on its own. The sunset/sunrise times, Darkroom and Pause sit in one compact row. A loopback-only HTTP server (`ControlServer.swift`, `127.0.0.1:47820`) exposes `GET /state`, `POST /adjust {deltaPercent}` and `POST /toggle {enabled?}` to local clients, authenticated by a per-install 0600 token file in Application Support (`X-Sandia-Token`). The Stream Deck plugin lives in `stream-deck/` (`fr.jbahu.sandia.warmth`) and calls those routes; it launches Sandia in the background on the first rotation if needed.
- **Why:** requested by Jonathan — two sliders were redundant because only the current schedule phase matters in everyday use, and he wanted the Stream Deck + dial to move the same active filter. Loopback binding plus a custom header token prevents a random web page from driving the filter through localhost.
- **Alternatives:** letting the dial set a separate temporary manual override (rejected: it would diverge from the bar and the stored day/night setting); no authentication (rejected: CSRF from a browser); adding an MCP server to Sandia (unnecessary for a single plugin; an HTTP endpoint is simpler and testable with curl).

## 2026-11-13 English base language, French localization

- **Decision:** the views keep English literals as their base wording, `Resources/en.lproj/Localizable.strings` repeats them, and `Resources/fr.lproj/Localizable.strings` holds the French translation. `CFBundleDevelopmentRegion` is `en` and both localizations are declared in `AppInfo.plist`. `bundle.sh` copies every `*.lproj` into the hand-made app.
- **Why:** the repository and its README are public in English, while the Macs it runs on are French; macOS then picks French automatically on a French system and English everywhere else.
- **Caveat:** a string passed as a `String` parameter to a helper is not localized by SwiftUI's `Text`; it goes through `L(_:)` or the helper receives an already-localized value.

## 2026-10-17 Keyboard backlight uses the private `KeyboardBrightnessClient` (CoreBrightness)

- **Decision:** the menu's keyboard backlight slider and "Adjust keyboard in low light" item call `KeyboardBrightnessClient` from `/System/Library/PrivateFrameworks/CoreBrightness.framework`, loaded with `dlopen` and the Objective-C runtime (`KeyboardBacklight.swift`). Selectors: `copyKeyboardBacklightIDs`, `brightnessForKeyboard:` (float 0 to 1), `setBrightness:forKeyboard:` (BOOL), `isAutoBrightnessEnabledForKeyboard:` and `enableAutoBrightness:forKeyboard:` (BOOL). Type encodings read with `method_getTypeEncoding` on a Mac16,1, macOS 27.0.1, 2026-10-17; a write of 0.4 then 0 read back correctly.
- **Why:** macOS has no public API for the keyboard backlight.
- **Risk:** a future macOS can rename or remove it. Every selector is checked with `responds(to:)`, and the menu hides the keyboard section when the class or a backlight ID is missing (desktop Macs, external keyboards).
- **Menu alignment:** custom menu item views use a 27 pt leading and 13 pt trailing inset, measured from where macOS 27 draws standard item titles and the end of the key-equivalent column. They are fixed numbers, so recheck them after a major macOS update.
