# Design Document — Lune
### Native macOS Navidrome Client
**Version:** 1.3 (standard components)
**Date:** 2026-12-12

---

## 1. Visual Design

### 1.1 Source of the rules
Lune uses the house brand from sahilsaleem.com, in
[`docs/redesign/design.md` in SahilUX/sahilsaleem.com](https://github.com/SahilUX/sahilsaleem.com/blob/main/docs/redesign/design.md).
Two sections of it govern every screen; read them before you change one:

- **1e, page rules** ([link](https://github.com/SahilUX/sahilsaleem.com/blob/main/docs/redesign/design.md#1e-page-rules-hierarchy-lists-actions-sahil-2026-12-10)):
  one roomy row per item, details on their own page or drawer, one clear primary action, actions styled by kind,
  one title per page, and no "Use system colors" option.
- **1f, standard components** ([link](https://github.com/SahilUX/sahilsaleem.com/blob/main/docs/redesign/design.md#1f-standard-components-sahil-2026-12-11)):
  the same sidebar, top bar, rows, buttons, fields, switches, segmented control, sheets, confirm dialog, chips,
  empty, loading and error states, About screen and icon tile in every app. Only the accent changes between apps.

[`docs/redesign-2026.md`](docs/redesign-2026.md) records the first redesign's decisions (D1 to D8).
[`docs/redesign-2026/components-screens/index.html`](docs/redesign-2026/components-screens/index.html) shows every
window and page before and after the 1e/1f pass, in light and dark, and lists where Lune departs from 1f.

The components live in `Lune/Components/LuneDesign.swift` (tokens, type, buttons, rows, fields, switch,
segmented control, chips, empty and error states, confirm dialog, icon tile), `Lune/Components/LuneChrome.swift`
(top bar, Back, window drag area) and `Lune/Views/Sidebar/SidebarView.swift` (the sidebar). Build new screens from
them, not from system styles, and don't draw a screen's own button, row or Back.

### 1.2 Colour
The 1f.0 tokens. Lune's accent is pink.

| Token | Light | Dark | In code |
|---|---|---|---|
| ground | `#FFFFFF` | `#111111` | `LuneColor.ground` |
| ink | `#111111` | `#FFFFFF` | `LuneColor.ink` |
| muted | `#555555` | `#BDBDBD` | `LuneColor.inkMuted` |
| surface | `#F0F0F0` | `#242424` | `LuneColor.fill` / `surface` |
| raised | `#FFFFFF` | `#1E1E1E` | `LuneColor.raised` (sheets, drawer, dialogs) |
| primary / on-primary | `#111111` / white | white / `#111111` | `LunePrimaryButtonStyle`, selected segment |
| danger / on-danger | `#C8102E` / white | `#FF6B7D` / `#111111` | `LuneDestructiveButtonStyle`, error text |
| danger-tint | `#FDE2E7` | `#4A1521` | `LuneErrorBox`, error fields |
| accent / on-accent | pink `#FF2E88` / `#111111` | same | selected sidebar row, switch on, accent chip |
| focus | ink `#111111` | white `#FFFFFF` | `LuneFocusRing` |
| scrim | black 50% | black 60% | behind the drawer |

Text on pink is always `#111111`, and pink never sits behind more than a short label. There is no "Use system
colors" setting: Lune follows the Mac's light or dark appearance, always in these palettes. The full-screen
player is always dark.

### 1.3 Typography
Archivo (variable, SIL OFL 1.1) ships in `Lune/Resources/Fonts` and is registered at launch.
`LuneFont` falls back to the system font if registration fails. The 1f.0 scale: large title 44 and numeral 96
(width 62, weight 900), sheet title 28 (same cut), bar title and row name 17 bold, button 17 bold, body 16,
action 16 semibold, detail 14, section heading 15 bold (muted), label 13 semibold. No eyebrows. macOS keeps its
own fonts in menus and alerts.

### 1.4 Hierarchy and actions
- One filled primary action per page. In forms and flows it is pinned in the dock (`LuneFooter`); a list page
  has none pinned.
- Every page starts with the top bar (`LuneTopBar`) and a large title (`LunePageHeader`) with one muted line.
  The bar title fades in when the large title scrolls away.
- Lists are one 1f.8 row per item (`LuneRowContent` in a `RowButtonStyle` button): a 40 leading, the name, one
  detail line, an optional value or chip, a chevron when it opens something. No inline actions: they live on the
  item's drawer or page and in the context menu.
- Neutral secondary actions are plain text (`LunePlainButtonStyle`). Edits are an icon beside the thing.
- Destructive actions are a red button alone at the end of the content (`LuneDestructiveButton`), with a trash
  icon only when something is deleted, and always confirmed in Lune's own dialog (`LuneConfirmDialog`).
- Image tiles have no container: artwork, then the title and one muted line under it.
- Empty states (`LuneMessageView`), inline errors (`LuneErrorBox`) and loading skeletons (`SkeletonRows`) follow 1f.14.

---

## 2. Layout & Navigation

### 2.1 Window Structure
```
┌──────────────┬──────────────────────────────────────────────┐
│ ● ● ●        │  Top bar (Back · bar title · one action)     │
│ [icon] Lune  │  Large title                                 │
│              │  Muted line                                  │
│  Search      │  [search] [sort] [view]                      │
│  Artists     │                                              │
│  Albums      │  Content                     ┌──────────────┤
│  Songs       │                              │ Detail drawer│
│  Genres      │                              │ (album,      │
│  Favorites   │                              │  artist,     │
│  Last.fm     │                              │  genre,      │
│  Playlists   │                              │  playlist)   │
│  …           │                              │              │
│  Settings    ├──────────────────────────────┴──────────────┤
│  About Lune  │  Now Playing bar                             │
└──────────────┴──────────────────────────────────────────────┘
```

### 2.2 Navigation Model
- The title bar is hidden (`.windowStyle(.hiddenTitleBar)`) and the window buttons sit over the top of the
  sidebar. The sidebar is Lune's own 260 pt column (1f.2), not `NavigationSplitView`: the app tile and name, the
  destinations (Command-1 to Command-7), the playlists under a "Playlists" heading, and Settings and About Lune at
  the bottom. The selected row is pink with `#111111` content. `AppRouter.shared.selection` holds the selection,
  so the app menu's About Lune and Settings (Command-,) open those pages in the main window, closing a player
  overlay first. Before a server is set up, Settings is disabled and About Lune shows over the connect screen
  with Back. Lune has one main window (File > New Window is removed), since the selection is shared.
- The sidebar column is one stop in the Tab loop: while it has focus, the up and down arrows move the
  selection through every row, playlists included, and the selected row shows the focus ring.
- The playback bar stays at the bottom of every page, Settings and About included; a page's pinned dock sits
  above it.
- Every page has the 1f.3 top bar, which is also the window's drag area. Pages below a sidebar destination
  (Settings sections, a pinned certificate, the drawer) have the Back capsule; Command-[ goes back.
- Album, artist, genre and playlist details open in a drawer from the right (`DrawerModel`). Opening an album
  from an artist drawer, or Show Album and Show Artist on a song row, pushes onto the drawer's stack, and Back
  returns. Esc, Back or clicking outside closes it. Changing the sidebar item closes it.
- A sidebar playlist opens its drawer over the page that was on screen, and stays selected while the drawer is
  open. Closing the drawer selects that page again. Playlist rows are numbered by position, not by album track.
- While a drawer is open, the page behind it leaves the keyboard loop and the accessibility tree, and focus moves
  to the drawer's Back. Closing it returns focus to the tile or row that opened it. While a player overlay covers
  the drawer, Esc closes the player, not the drawer.
- Search is a sidebar item and Edit > Find (Cmd-F), which also puts the cursor in its field. A bare F opens the
  full player, except while typing in a text field or with a modifier held. Shuffle all is the Songs page's
  top-bar action.
- Keyboard focus is the 1f ring: 3 pt in ink: #111 (light) or white (dark), 2 pt outside the control, following its
  radius (`LuneFocusRing`). Lune's button styles, fields and switches draw it in place of the system ring.
- The expanded and full-screen players are overlays. The queue is a sheet with Done pinned at the bottom.
- Settings is a page in the main window: Server, Playback, Cache and Last.fm as rows, each opening its own page.
  Playback, Cache and the Last.fm switch apply at once; Server details are saved with the pinned Save. Under each server
  address field (here and in onboarding), a one-line muted note (`PlainHTTPNote`) warns when the address is plain
  `http://` to a host other than localhost; it never blocks Test connection or Save.
- Playback has a Sound section with Volume levelling (Off, By song, By album). It scales the player volume by the
  song's ReplayGain and never raises it above the volume slider.
- About Lune is the 1f.15 About page: icon tile, name, version, one sentence, then Made by, Privacy policy,
  Send feedback, Open-source licences (a sheet), GitHub and Support my work (it unlocks nothing, and a Mac App
  Store build leaves it out through the `APP_STORE` compilation condition).
- Certificate warnings stay native alerts.
- A failed load never reads as an empty library: the collection pages, Search and the detail drawers say what
  failed and offer Try again. A song that can't play says so in the playback bar, and Play tries it again.
- The Dock icon's menu has the playing song, Play or Pause, Next Track and Previous Track.

### 2.3 Key Views

**AlbumGridView** — page with search, sort and genre filter, in grid or list. Selecting an album opens its drawer.

**AlbumDetailView** — drawer content: title, cover, artist (opens the artist), facts line, Play and Add to queue, track rows.

**NowPlayingView** — expanded player: artwork or vinyl, title, format line, lyrics panel, transport at the bottom.

**FullPlayerView** — full-screen player, always dark, with the same transport.

**QueueView** — sheet with drag to reorder, remove, Clear the queue (confirmed) and Done.

**SearchView** — artists, albums and songs from the server as you type. Opened from the sidebar or Edit > Find (Cmd-F). Results open in the drawer.

**LastFMStatsView** — Recent, Tracks, Artists and Albums lists with a period menu. Rows are ranked, and open the matching album or artist in the drawer when the library has it.

### 2.4 Screenshots
Debug builds can draw every screen from invented fixtures, without a server, Keychain or Last.fm account. Build with a
separate bundle id so the fixtures never touch your own settings, then set `LUNE_SNAPSHOT_DIR`:

```sh
xcodebuild -project Lune.xcodeproj -scheme Lune -configuration Debug CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath build/snapshots PRODUCT_BUNDLE_IDENTIFIER=com.sahil.lune.snapshots build
open -n -W build/snapshots/Build/Products/Debug/Lune.app --env LUNE_SNAPSHOT_DIR=/tmp/lune-shots \
  --args -ApplePersistenceIgnoreState YES
```

`LUNE_SNAPSHOT_ONLY=albums,queue` limits the run to some scenarios. The harness is in
`Lune/Utilities/SnapshotMode.swift`. It refuses to run under the release bundle id.
The run also writes `menus.txt`, the menu bar's items and shortcuts, since the menu bar can't be captured
as an image.

### 2.5 App icon
The icon is the approved `public/icons/apps/lune.svg` from the sahilsaleem.com repository, kept byte for
byte in `scripts/app-icon.svg`. `swift scripts/app-icon.swift scripts/app-icon.svg Lune/Assets.xcassets/AppIcon.appiconset`
writes every size. Don't redraw the crescent, the pink dot or the S. signature.
The script scales the art (crescent, dot and S. together) to 0.88 about the centre, in memory, inside the
unchanged rounded tile, so the S. clears the tile's corner by at least 3% of the icon width (about 5%
at 0.88; at full size it crosses the corner). Keep that scale, and never move or resize the S. on its own.

---

## 3. Architecture

### 3.1 Technology Stack
| Layer | Technology |
|---|---|
| UI | SwiftUI |
| Audio | AVFoundation (`AVPlayer` + `AVPlayerItem`) |
| Networking | `URLSession` (async/await) |
| Persistence | SwiftData (library cache, queue, settings) |
| Credentials | Keychain via `Security` framework |
| Now Playing | `MPNowPlayingInfoCenter`, `MPRemoteCommandCenter` |
| Image cache | `NSCache` + disk cache in Application Support |

### 3.2 Package Structure
```
Lune/
├── App/
│   ├── LuneApp.swift           # @main entry point
│   └── AppDelegate.swift       # Menu bar extra, app lifecycle
├── API/
│   ├── SubsonicClient.swift     # All API calls
│   ├── SubsonicModels.swift     # Codable response types
│   ├── LastFMClient.swift       # Last.fm API + OAuth flow
│   └── APIError.swift
├── Audio/
│   ├── PlayerEngine.swift       # AVPlayer wrapper, singleton
│   ├── PlaybackQueue.swift      # Observable queue state
│   └── NowPlayingBridge.swift   # MPNowPlayingInfoCenter
├── Cache/
│   ├── TrackCache.swift         # Disk cache for audio files
│   └── ImageCache.swift         # In-memory + disk art cache
├── Models/
│   ├── Song.swift
│   ├── Album.swift
│   ├── Artist.swift
│   └── Playlist.swift
├── Persistence/
│   └── LibraryStore.swift       # SwiftData container
├── Views/
│   ├── Sidebar/
│   ├── Library/
│   │   ├── ArtistListView.swift
│   │   ├── AlbumGridView.swift
│   │   ├── AlbumDetailView.swift
│   │   ├── SongListView.swift
│   │   ├── GenreListView.swift
│   │   ├── FavoritesView.swift
│   │   └── LastFMStatsView.swift     # Recent scrobbles + top tracks/artists/albums
│   ├── NowPlaying/
│   │   ├── NowPlayingBar.swift
│   │   └── NowPlayingView.swift
│   ├── Queue/
│   │   └── QueueView.swift
│   ├── Playlists/
│   │   ├── PlaylistListView.swift
│   │   └── PlaylistDetailView.swift
│   ├── Search/
│   │   └── SearchView.swift
│   └── Settings/
│       └── SettingsView.swift
└── Utilities/
    ├── ColorExtractor.swift     # Dominant color from album art
    └── DurationFormatter.swift
```

### 3.3 State Management
```
                     ┌─────────────────┐
                     │  PlayerEngine   │  @Observable singleton
                     │  (AVPlayer)     │  owns playback state
                     └────────┬────────┘
                              │ publishes
              ┌───────────────┼───────────────┐
              ▼               ▼               ▼
         NowPlayingBar   NowPlayingView   QueueView
```

- `PlayerEngine` is an `@Observable` class injected via `.environment`
- `LibraryStore` (SwiftData) owns cached library data
- `SubsonicClient` is stateless — pure async functions, takes server config

### 3.4 Audio Streaming Flow
```
User taps Play
   → PlayerEngine.play(song:)
   → Check TrackCache for local file
       → Hit: AVPlayer(url: localFileURL)
       → Miss: AVPlayer(url: streamURL + apiKey) — streams directly
   → AVPlayerItem plays
   → TrackCache.store() saves bytes as they arrive (for future offline)
```

### 3.5 Subsonic API Mapping
| Feature | Subsonic Endpoint |
|---|---|
| Browse artists | `getArtists` |
| Browse albums | `getArtist`, `getAlbumList2` |
| Album detail | `getAlbum` |
| Stream | `stream` |
| Cover art | `getCoverArt` |
| Search | `search3` |
| Playlists | `getPlaylists`, `getPlaylist`, `createPlaylist`, `updatePlaylist`, `deletePlaylist` |
| Star/Unstar | `star`, `unstar` |
| Scrobble | `scrobble` |

### 3.6 Last.fm Integration
**Authentication Flow:**
1. User initiates "Sign in with Last.fm" in Settings
2. `LastFMClient.getToken()` fetches auth token from Last.fm API
3. `LastFMClient.openAuthPage(token:)` opens browser to Last.fm authorization page
4. User approves + returns to Lune
5. `LastFMClient.getSession(token:)` exchanges token for session key
6. Session key + username stored in UserDefaults (persisted)

**Disconnecting:** Removes the session, then the username, and turns scrobbling off. If the Keychain refuses to remove the
session, the account stays as it was and the Last.fm page shows an error, so the user can try again.

**Scrobbling:**
- `PlayerEngine` calls `LastFMClient.updateNowPlaying(song:)` when track starts
- `PlayerEngine` calls `LastFMClient.scrobble(song:startedAt:duration:)` when track reaches 50% or 4 minutes (whichever comes first)
- Both methods fire-and-forget (no UI blocking)

**Stats:**
- `LastFMStatsView` fetches via `LastFMClient.getRecentTracks()`, `.getTopTracks(period:)`, `.getTopArtists(period:)`, `.getTopAlbums(period:)`
- All methods use Last.fm API with embedded app credentials (Secrets.swift)
- Images loaded via `AsyncImage(url:)` directly from Last.fm URLs (not Subsonic cover art IDs)

---

## 4. Data Models

```swift
struct Song: Identifiable, Codable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let albumId: String
    let duration: Int        // seconds
    let trackNumber: Int?
    let year: Int?
    let coverArtId: String?
    let isStarred: Bool
}

struct Album: Identifiable, Codable {
    let id: String
    let name: String
    let artist: String
    let artistId: String
    let coverArtId: String?
    let songCount: Int
    let duration: Int
    let year: Int?
    let genre: String?
}

struct Artist: Identifiable, Codable {
    let id: String
    let name: String
    let albumCount: Int
    let coverArtId: String?
}

struct Playlist: Identifiable, Codable {
    let id: String
    let name: String
    let songCount: Int
    let duration: Int
    var songs: [Song]
}
```

---

## 5. Settings

Stored in `UserDefaults` (non-sensitive) and Keychain (password, or an API key if you sign in with one):

| Setting | Storage | Default |
|---|---|---|
| Server URL | UserDefaults | — |
| Username | UserDefaults | — |
| Password | Keychain | — |
| Sign-in method | UserDefaults (`serverConfig.authMethod`) | Password |
| API key | Keychain (`serverAPIKey`) | — |
| Stream quality (bitrate cap) | UserDefaults | Original |
| Cache size limit | UserDefaults | 2 GB |
| Menu bar player enabled | UserDefaults | true |
| Volume levelling (`replayGainMode`) | UserDefaults | Off |
| Last.fm session key | Keychain (`lastfmSessionKey`) | — |
| Last.fm username | UserDefaults | — |
| Last.fm scrobbling enabled | UserDefaults | false |

Secrets are in the data protection keychain, where any build signed by the same team can read them. Versions up to 1.1
used the login keychain. Lune copies those items once, checks that each copy reads back, and leaves the old ones in place
for older versions. A new login doesn't change the old item; removing a login removes both. If macOS won't let Lune read
an old item, Lune asks the user to sign in again. If it won't let Lune delete one, Lune stops using it, and a note
on the Server or Last.fm page in Settings names the item to delete in Keychain Access, such as “Lune (serverAPIKey)”.
The note stays until Lune quits, removes the old item, or saves a login of the same kind again.

Lune runs in the App Sandbox, so its settings and caches live in `~/Library/Containers/com.sahil.lune`. The first time
a sandboxed Lune opens, macOS creates that folder and brings over what an earlier version left: the settings file by
itself, and the folders `Lune/Resources/container-migration.plist` lists: the caches in
`~/Library/Application Support/Lune`, and the system's URL cache in `~/Library/Caches/com.sahil.lune`. The URL cache can
hold signed request URLs from old versions, and Lune empties it at launch, which it can only do inside the container.
macOS does this once and it doesn't run in reverse: an older, unsandboxed Lune doesn't look in the container.

---

## 6. Keyboard Shortcuts

| Action | Shortcut |
|---|---|
| Play / Pause | Space |
| Next Track | ⌘→ |
| Previous Track | ⌘← |
| Seek +10s | ⌥→ |
| Seek -10s | ⌥← |
| Volume Up | ⌘↑ |
| Volume Down | ⌘↓ |
| Toggle Queue | ⌘U |
| Search | ⌘F |
| Now Playing | ⌘L |
| Full-screen player | F |
| Star current track | ⌘D |
| Sidebar destinations | ⌘1 to ⌘7 |
| Back | ⌘[ |
| Settings | ⌘, |

---

## 7. Menu Bar Extra (Optional)

When enabled in settings, Lune shows a mini-player in the macOS menu bar:
- Click icon to expand popover
- Popover shows: art thumbnail, title, artist, play/pause/skip buttons, seek bar
- Lune can continue playing with main window closed when menu bar player is active
