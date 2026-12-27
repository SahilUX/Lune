# Lune

A native macOS music client for Navidrome and other Subsonic servers, with Last.fm scrobbling. Swift 6, SwiftUI, macOS 14+. The Xcode project is `Lune.xcodeproj`, generated from `project.yml` with XcodeGen and committed. Everything is in one app target, `Lune`; there are no third-party dependencies.

See `README.md` for features and setup, `DESIGN.md` for the UI reference, and `PRD.md` and `BRD.md` for the requirements (parts of `PRD.md` and `BRD.md` predate the 1.0 release).

## Layout

- `Lune/API/`: Subsonic and Last.fm clients, lyrics, TLS certificate pinning (`ServerTrust.swift`, `PinnedAssetLoader.swift`).
- `Lune/Audio/`: playback engine, queue and Now Playing integration.
- `Lune/Cache/`: offline track cache and image cache.
- `Lune/Persistence/`: the library store and Keychain access (settings live in `UserDefaults`).
- `Lune/Models/`, `Lune/Components/`, `Lune/Utilities/`, `Lune/Views/`: models, shared UI and the screens.
- `scripts/release.sh`: builds a notarized DMG (see "Releasing").

## Build and test

Xcode builds only run on macOS. The commands below are for a Mac with Xcode (`project.yml` sets Xcode 16 as the minimum).

1. Copy `Lune/Config/Secrets.swift.template` to `Lune/Config/Secrets.swift`. The file is gitignored. Placeholder keys are enough to compile; real Last.fm keys are only needed to scrobble.
2. Build:

   ```sh
   xcodebuild -project Lune.xcodeproj -scheme Lune -configuration Debug CODE_SIGNING_ALLOWED=NO build
   ```

   Verified 2026-11-27 on macOS 27.0.1 with Xcode 27.2 from a fresh clone: `BUILD SUCCEEDED` in about 22 seconds with no signing setup. (Add `-derivedDataPath <dir>` to keep the build products out of Xcode's shared DerivedData.) Building from Xcode with Cmd+B also works.
3. Test:

   ```sh
   xcodebuild -project Lune.xcodeproj -scheme Lune -configuration Debug CODE_SIGNING_ALLOWED=NO -derivedDataPath ./.dd test
   ```

   Verified 2026-12-27 with Xcode 27.3: 45 tests, `TEST SUCCEEDED`. The tests are XCTest, in `LuneTests/`. The target is not hosted by the app, because a hosted run would launch Lune with the real settings and Keychain. It compiles the app's Swift sources (all but `Lune/App/LuneApp.swift`) into the test bundle, so tests use app types directly, without `@testable import Lune`. Tests must not touch the network, the Keychain or the shared singletons. They don't cover the UI, so also check a change by using the app against a Navidrome server.

If you change `project.yml`, or add, move or remove a source, test or fixture file, run `xcodegen generate` and commit the regenerated `Lune.xcodeproj` and `Lune/Info.plist`. The app version (`CFBundleShortVersionString`) and build number (`CURRENT_PROJECT_VERSION`) are set in `project.yml`; editing the plist alone gets reset. Verified 2026-12-20 with XcodeGen 2.46.0.

## Conventions

- Swift 6 strict concurrency: mark UI types `@MainActor`, keep shared state in actors or `@Observable` types, and avoid `@unchecked Sendable` and `nonisolated(unsafe)` (the certificate-pinning code uses the former; don't add more without a comment saying why).
- SwiftUI for all UI. No third-party packages; use system frameworks.
- Credentials go in the Keychain, never in `UserDefaults` or source. They go through `KeychainStore`, which uses the data protection keychain; builds without signing fall back to the login keychain. Never commit `Lune/Config/Secrets.swift`.
- Certificate trust is pinned per host, with normal TLS checks everywhere else. Don't add a code path that accepts any certificate.
- The app is sandboxed (`Lune/Lune.entitlements`, generated from `project.yml`). A feature that needs files, devices or incoming connections needs its own entitlement. Builds made with `CODE_SIGNING_ALLOWED=NO` have no entitlements, so they run outside the sandbox: check sandbox behaviour with a signed build.
- Stored data (UserDefaults keys, Keychain items, the track cache layout) is read by every installed version. Changing it needs a migration.
- Branch from `main`, keep commits focused, and open a pull request.

## Releasing

`scripts/release.sh` builds a signed, notarized Developer ID DMG; `README.md` ("Releasing") has the steps and prerequisites. It needs the maintainer's signing certificate and notarytool profile, so it only runs on the maintainer's Mac.

`scripts/testflight.sh` builds a package for internal TestFlight testers, with the same limits. It uploads only with `--upload`.

Don't release a build with the sandbox, as a DMG or on TestFlight beyond internal testers, until a signed build has been tried over a real 1.1 installation: check that settings, caches, saved logins, Last.fm and a pinned certificate carry over. Tests of unsigned builds don't run in the sandbox, and the move into it is one-way.
