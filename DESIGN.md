# Design Document — Lune
### Native macOS Navidrome Client
**Version:** 1.2 (redesign 2026)
**Date:** 2026-12-11

---

## 1. Visual Design

### 1.1 Source of the rules
Lune uses the house brand from sahilsaleem.com. The rules live in section 1e ("Page rules: hierarchy, lists, actions") of
[`docs/redesign/design.md` in SahilUX/sahilsaleem.com](https://github.com/SahilUX/sahilsaleem.com/blob/main/docs/redesign/design.md#1e-page-rules-hierarchy-lists-actions-sahil-2026-12-10).
Read that section before you change a screen. [`docs/redesign-2026.md`](docs/redesign-2026.md) records how
the rules apply to Lune (decisions D1 to D8), and
[`docs/redesign-2026/screens/index.html`](docs/redesign-2026/screens/index.html) shows every screen before and after the change.

The shared pieces are in `Lune/Components/LuneDesign.swift` (colours, type, metrics, buttons, fields, page
header, message view, footer) and `Lune/Components/DetailDrawer.swift` (the detail drawer). Build new screens from
them, not from system styles.

### 1.2 Colour
Lune uses black and white. Colour comes from album artwork.

| Role | Light | Dark | Token |
|---|---|---|---|
| Ground | `#FFFFFF` | `#111111` | `LuneColor.ground` |
| Main text | `#111111` | `#FFFFFF` | `LuneColor.ink` |
| Secondary text | `#555555` | `#BDBDBD` | `LuneColor.inkMuted` |
| Control fills | `#F0F0F0` | `#242424` | `LuneColor.fill` |
| Primary action | `#111111`, white text | `#111111`, white text, hairline | `LunePrimaryButtonStyle` |
| Selected navigation | ink fill, ground text | ink fill, ground text | `LuneColor.selectedFill` |
| Keyboard focus | cobalt `#1F35C9` | lime `#C6E33A` | `LuneColor.focus` |
| Destructive | `#C8102E` fill, white text | same | `LuneDestructiveButtonStyle` |

Pink `#FF2E88` is only for small marks, such as a starred heart. Never put text on pink. There is no
"use system colours" setting. The full-screen player is always dark.

### 1.3 Typography
Archivo (variable, SIL OFL 1.1) ships in `Lune/Resources/Fonts` and is registered at launch.
`LuneFont` falls back to the system font if registration fails.

- Headings: Archivo width 62, weight 900. 38 pt for a page title (`LuneFont.display`), 26 pt for a smaller
  heading (`LuneFont.heading`), 20 pt for a section.
- Body: regular-width Archivo, 14 pt. Metadata: 12 pt, in secondary text.
- No eyebrows (small labels above headings). Put context in the heading or the line under it.
- macOS keeps its own fonts in menus, title bars, alerts and the Settings tab bar.

### 1.4 Hierarchy and actions
- One filled (primary) action per screen. In forms and flows it is pinned at the bottom in a `LuneFooter`.
- Every page starts with a large title (`LunePageHeader`) and a muted line under it.
- Lists are one roomy row per item: artwork, name, one detail line. Details and actions open on the item's
  drawer or page.
- Neutral secondary actions are plain text (`LunePlainButtonStyle`).
- Destructive actions are a red button with a trash icon (`LuneDestructiveButton`), shown alone and always
  confirmed first.
- Image tiles have no container: artwork, then the title and one muted line under it.
- Empty states and errors are separate (`LuneMessageView`). An error gives a "Try again" action.

---

## 2. Layout & Navigation

### 2.1 Window Structure
```
┌─────────────────────────────────────────────────────────────┐
│  Title bar                                                  │
├──────────────┬──────────────────────────────────────────────┤
│  Lune        │  Large title                                 │
│  Shuffle all │  Muted line                                  │
│              │  [search] [sort] [view]            [Primary] │
│  Search      │                                              │
│  Artists     │                                              │
│  Albums      │  Content                     ┌──────────────┤
│  Songs       │                              │ Detail drawer│
│  Genres      │                              │ (album,      │
│  Favorites   │                              │  artist,     │
│  Last.fm     │                              │  genre,      │
│              │                              │  playlist)   │
│  Playlists   │                              │              │
├──────────────┴──────────────────────────────┴──────────────┤
│  Now Playing bar (76 pt, filled strip)                      │
└─────────────────────────────────────────────────────────────┘
```

### 2.2 Navigation Model
- `NavigationSplitView` with the sidebar and one page per sidebar item. The sidebar is a native
  `List(selection:)`; the selected row draws the ink fill itself, because the system highlight ignores the tint.
  The window has no toolbar (each page draws its own title); the sidebar toggle is View > Show Sidebar (Ctrl-Cmd-S).
- Album, artist, genre and playlist details open in a drawer from the right (`DrawerModel`). Opening an album
  from an artist drawer, or Show Album and Show Artist on a song row, pushes onto the drawer's stack, and Back
  returns. Esc, Back or clicking outside closes it. Changing the sidebar item closes it.
- A sidebar playlist opens its drawer over the page that was on screen, and stays selected while the drawer is
  open. Closing the drawer selects that page again. Playlist rows are numbered by position, not by album track.
- While a drawer is open, the page behind it leaves the keyboard loop and the accessibility tree, and focus moves
  to the drawer's Back. Closing it returns focus to the tile or row that opened it. While a player overlay covers
  the drawer, Esc closes the player, not the drawer.
- Search is a sidebar item and Edit > Find (Cmd-F), which also puts the cursor in its field. A bare F opens the
  full player, except while typing in a text field or with a modifier held.
- Keyboard focus is a 2 pt cobalt (light) or lime (dark) ring 3 pt outside the control (`LuneFocusRing`). Lune's
  button styles and fields draw it in place of the system ring; native menus, pickers and toggles keep theirs.
- The expanded and full-screen players are overlays. The queue is a sheet with Done pinned at the bottom.
- Settings has four tabs (Server, Playback, Cache, Last.fm). Playback, Cache and the Last.fm toggle apply at
  once. Server details are saved with Save. Under each server address field (here and in onboarding), a one-line
  muted note (`PlainHTTPNote`) warns when the address is plain `http://` to a host other than localhost; it never
  blocks Test connection or Save. Each tab has a muted "About Lune" link, the only About entry besides the app menu.
- Certificate warnings stay native alerts.

### 2.3 Key Views

**AlbumGridView** — page with search, sort and genre filter, in grid or list. Selecting an album opens its drawer.

**AlbumDetailView** — drawer content: title, cover, artist (opens the artist), facts line, Play and Add to queue, track rows.

**NowPlayingView** — expanded player: artwork or vinyl, title, format line, lyrics panel, transport at the bottom.

**FullPlayerView** — full-screen player, always dark, with the same transport.

**QueueView** — sheet with drag to reorder, remove, Clear queue (confirmed) and Done.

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
| Menu bar player enabled | UserDefaults | false |
| ReplayGain mode | UserDefaults | Track |
| Last.fm session key | UserDefaults | — |
| Last.fm username | UserDefaults | — |
| Last.fm scrobbling enabled | UserDefaults | false |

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
| Star current track | ⌘D |

---

## 7. Menu Bar Extra (Optional)

When enabled in settings, Lune shows a mini-player in the macOS menu bar:
- Click icon to expand popover
- Popover shows: art thumbnail, title, artist, play/pause/skip buttons, seek bar
- Lune can continue playing with main window closed when menu bar player is active
