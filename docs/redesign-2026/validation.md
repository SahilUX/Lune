# Redesign validation

The redesign follows the recommended choices in `docs/redesign-2026.md` and the page rules linked from `DESIGN.md`.

- Unsigned Debug and Release builds pass on macOS with Xcode.
- `xcodebuild test` reports that the Lune scheme is not configured for testing. No test suite ran.
- Native Debug fixture captures cover library collections and drawers, Search, queue, players, onboarding, certificate alerts, Settings, Last.fm states and About in both appearances. See [paired screenshots](screens/index.html).
- Snapshot mode uses a separate bundle identifier, temporary caches and invented data. It blocks Keychain access and server loading. Release excludes the fixture implementation.
- Review fixes restore native sidebar selection, expose Find with Command-F, add playlist drawers and position numbers, use the approved icon, and keep Escape and focus on the foreground presentation.

The screenshots do not prove live Subsonic playback, fallback between server addresses, certificate pinning against a server, Last.fm authorization, media keys or native full-screen transitions. These require runtime checks. The installed app and personal accounts were not used.

The app menu is recorded as `screens/after/menus.txt`. Privacy opens the published external policy rather than an app page. Track commands remain native context menus. Some newly reachable states have no before capture; the index labels those gaps.
