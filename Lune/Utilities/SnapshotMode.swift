#if DEBUG
import AppKit
import SwiftUI

// MARK: - Snapshot mode
//
// A Debug-only demo mode that renders every screen with invented fixture data and saves a
// PNG of each one, in light and dark. It exists so a redesign can be reviewed with
// before-and-after screenshots without a server, an account or anyone's listening history.
//
// It only runs when `LUNE_SNAPSHOT_DIR` is set, and refuses to run under the shipping bundle
// identifier, so it never shares the real app's UserDefaults domain. While it runs, the
// Keychain is never touched, the library never loads from a server, and the image and track
// caches live in a temporary folder. Build it with a separate identifier, for example:
//
//   xcodebuild ... PRODUCT_BUNDLE_IDENTIFIER=com.sahil.lune.snapshots
//   LUNE_SNAPSHOT_DIR=/tmp/shots path/to/Lune.app/Contents/MacOS/Lune
//
// `LUNE_SNAPSHOT_ONLY=albums,queue` limits the run to some scenarios.

enum SnapshotMode {
    static let outputDirectory: URL? = {
        guard let path = ProcessInfo.processInfo.environment["LUNE_SNAPSHOT_DIR"], !path.isEmpty else { return nil }
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID != "com.sahil.lune" else {
            fatalError("Snapshot mode needs its own bundle identifier so it can't read the real app's settings.")
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }()

    static var isActive: Bool { outputDirectory != nil }

    /// Caches go here while snapshotting, never into the real app's Application Support folder.
    static let scratchDirectory: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("lune-snapshots-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    static let onlyScenarios: Set<String>? = {
        guard let list = ProcessInfo.processInfo.environment["LUNE_SNAPSHOT_ONLY"], !list.isEmpty else { return nil }
        return Set(list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    }()
}

// MARK: - Scenarios

enum SnapshotWindow {
    case main, settings, about, menuBar, pip
}

enum SnapshotScenario: String, CaseIterable, Sendable {
    case albums
    case albumList = "album-list"
    case artists
    case artist
    case album
    case songs
    case genres
    case genre
    case favorites
    case favoritesEmpty = "favorite-empty"
    case playlist
    case playlistAlbum = "playlist-album"
    case playlistError = "playlist-error"
    case search
    case searchEmpty = "search-empty"
    case searchNone = "search-none"
    case focus
    case loading
    case queue
    case queueEmpty = "queue-empty"
    case idle
    case expanded
    case record
    case lyrics
    case noLyrics = "no-lyrics"
    case full
    case pip
    case menu
    case connect
    case connecting
    case connectError = "connect-error"
    case certificate
    case certificateChanged = "certificate-changed"
    case server
    case serverOK = "server-ok"
    case playback
    case cache
    case cacheCleared = "cache-cleared"
    case lastfmAccount = "lastfm-account"
    case lastfmAuthorize = "lastfm-authorize"
    case lastfmError = "lastfm-error"
    case lastfmConnected = "lastfm-connected"
    case stats
    case statsTracks = "stats-tracks"
    case statsArtists = "stats-artists"
    case statsAlbums = "stats-albums"
    case statsEmpty = "stats-empty"
    case statsError = "stats-error"
    case about
    case licences

    var title: String {
        switch self {
        case .albums: "Albums"
        case .albumList: "Albums as a list"
        case .artists: "Artists"
        case .artist: "Artist details"
        case .album: "Album details"
        case .songs: "Songs"
        case .genres: "Genres"
        case .genre: "Genre details"
        case .favorites: "Favorites"
        case .favoritesEmpty: "No favorites"
        case .playlist: "Playlist"
        case .playlistAlbum: "Playlist, then an album from it"
        case .search: "Search results"
        case .searchEmpty: "Search, nothing typed"
        case .searchNone: "Search, no matches"
        case .focus: "Keyboard focus ring (specimen)"
        case .playlistError: "Playlist failed to load"
        case .loading: "Library loading"
        case .queue: "Queue"
        case .queueEmpty: "Empty queue"
        case .idle: "Not playing"
        case .expanded: "Expanded player"
        case .record: "Vinyl player"
        case .lyrics: "Lyrics"
        case .noLyrics: "No lyrics"
        case .full: "Full player"
        case .pip: "Picture in picture"
        case .menu: "Menu bar player"
        case .connect: "Connect"
        case .connecting: "Connecting"
        case .connectError: "Connection error"
        case .certificate: "Certificate trust"
        case .certificateChanged: "Certificate changed"
        case .server: "Settings: Server"
        case .serverOK: "Settings: Server, connection tested"
        case .playback: "Settings: Playback"
        case .cache: "Settings: Cache"
        case .cacheCleared: "Settings: Cache, cleared"
        case .lastfmAccount: "Settings: Last.fm sign in"
        case .lastfmAuthorize: "Settings: Last.fm authorize"
        case .lastfmError: "Settings: Last.fm error"
        case .lastfmConnected: "Settings: Last.fm connected"
        case .stats: "Last.fm: Recent"
        case .statsTracks: "Last.fm: Top tracks"
        case .statsArtists: "Last.fm: Top artists"
        case .statsAlbums: "Last.fm: Top albums"
        case .statsEmpty: "Last.fm: No scrobbles"
        case .statsError: "Last.fm: Error"
        case .about: "About Lune"
        case .licences: "Open-source licences"
        }
    }

    var window: SnapshotWindow {
        switch self {
        case .server, .serverOK, .playback, .cache, .cacheCleared, .lastfmAccount, .lastfmAuthorize, .lastfmError, .lastfmConnected:
            .settings
        case .about, .licences: .about
        case .menu: .menuBar
        case .pip: .pip
        default: .main
        }
    }

    var sidebarItem: SidebarItem {
        switch self {
        case .artists, .artist: .artists
        case .songs, .loading: .songs
        case .genres, .genre: .genres
        case .favorites, .favoritesEmpty: .favorites
        case .playlist, .playlistAlbum, .playlistError: .playlist(SnapshotFixtures.playlists[0].id)
        case .search, .searchEmpty, .searchNone: .search
        case .stats, .statsTracks, .statsArtists, .statsAlbums, .statsEmpty, .statsError: .lastFMStats
        default: .albums
        }
    }

    /// The player overlays cover the whole window, sidebar included.
    var coversWindow: Bool {
        switch self {
        case .expanded, .record, .lyrics, .noLyrics, .full: true
        default: false
        }
    }

    var needsServer: Bool {
        switch self {
        case .connect, .connecting, .connectError, .certificate, .certificateChanged: false
        default: true
        }
    }

    /// What the drawer shows, bottom of its stack first. Playlists open from the sidebar.
    var drawerRoute: [DrawerRoute]? {
        switch self {
        case .album, .focus: [.album(SnapshotFixtures.albums[0])]
        case .artist: [.artist(SnapshotFixtures.artists[0])]
        case .genre: [.genre("Electronic")]
        case .playlistAlbum: [.playlist(SnapshotFixtures.playlists[0].id), .album(SnapshotFixtures.albums[2])]
        default: nil
        }
    }

    /// The query typed into Search, and whether the fixture server finds anything.
    var searchQuery: String? {
        switch self {
        case .search: "marina"
        case .searchNone: "zzyzx"
        case .searchEmpty: ""
        default: nil
        }
    }

    var isPlaying: Bool {
        switch self {
        case .idle, .connect, .connecting, .connectError, .certificate, .certificateChanged, .loading: false
        default: true
        }
    }

    /// Settings tab index: Server, Playback, Cache, Last.fm.
    var settingsTab: Int {
        switch self {
        case .playback: 1
        case .cache, .cacheCleared: 2
        case .lastfmAccount, .lastfmAuthorize, .lastfmError, .lastfmConnected: 3
        default: 0
        }
    }

    var statsTab: Int {
        switch self {
        case .statsTracks: 1
        case .statsArtists: 2
        case .statsAlbums: 3
        default: 0
        }
    }
}

/// What the views read on appear to put themselves in a scenario's state.
@MainActor
@Observable
final class SnapshotState {
    static let shared = SnapshotState()
    var scenario: SnapshotScenario?
    private init() {}

    static var current: SnapshotScenario? { SnapshotMode.isActive ? shared.scenario : nil }
}

// MARK: - Fixtures (invented names and artwork only)

enum SnapshotFixtures {
    static let palette: [(background: NSColor, ring: NSColor)] = [
        (rgb(0x111111), rgb(0xFF2E88)),
        (rgb(0xC6E33A), rgb(0x111111)),
        (rgb(0x1F35C9), rgb(0xFFFFFF)),
        (rgb(0xFF2E88), rgb(0x111111)),
        (rgb(0xFFB000), rgb(0x111111)),
        (rgb(0xF0F0F0), rgb(0x1F35C9)),
        (rgb(0x111111), rgb(0xC6E33A)),
        (rgb(0x1F35C9), rgb(0xFFB000)),
    ]

    private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// Abstract cover art for a fixture id ("fixture:3"), drawn on the fly.
    static func artwork(for id: String, size: Int) -> NSImage? {
        guard let n = Int(id.split(separator: ":").last ?? "") else { return nil }
        let colors = palette[n % palette.count]
        let side = CGFloat(max(size, 64))
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            colors.background.setFill()
            rect.fill()
            let ringWidth = side * 0.13
            let diameter = side * (0.78 + CGFloat(n % 3) * 0.08)
            let origin = CGPoint(x: side * (0.18 + CGFloat(n % 4) * 0.06), y: -side * (0.18 + CGFloat(n % 2) * 0.1))
            let ring = NSBezierPath(ovalIn: CGRect(origin: origin, size: CGSize(width: diameter, height: diameter)))
            ring.lineWidth = ringWidth
            colors.ring.withAlphaComponent(0.85).setStroke()
            ring.stroke()
            let dot = NSBezierPath(ovalIn: CGRect(x: side * 0.12, y: side * 0.7, width: side * 0.09, height: side * 0.09))
            colors.ring.setFill()
            dot.fill()
            return true
        }
    }

    private static let albumSpecs: [(name: String, artist: String, year: Int, genre: String, tracks: [String])] = [
        ("Low Tide Radio", "Marina Vale", 2024, "Electronic",
         ["Harbour Lights", "Slow Signal", "Salt and Static", "Paper Boats", "Night Ferry", "Shoreline (Reprise)"]),
        ("Quiet Hours", "The Quiet Hours", 2021, "Ambient",
         ["Before the Kettle", "Window Seat", "Dust in Sunlight", "Fourth Floor", "Late Bus"]),
        ("Copper Season", "Juniper Field", 2019, "Indie",
         ["Copper Season", "Thin Ice", "Old Maps", "Hollow Oak", "Rivers Know", "Ember", "Far Field"]),
        ("Glass Garden", "Lumen Choir", 2023, "Classical",
         ["Prelude in Glass", "Greenhouse", "Morning Hymn", "Petals", "Coda"]),
        ("Signals", "Paper Satellites", 2022, "Electronic",
         ["Uplink", "Orbit Song", "Ground Control", "Low Earth", "Static Bloom", "Re-entry"]),
        ("Velvet Hours", "Hollis Grey", 2018, "Soul",
         ["Velvet", "Call Me Later", "Sunday Coat", "Golden Mile", "Slow Burn"]),
        ("Saffron Delay", "Saffron Delay", 2025, "Jazz",
         ["Brass Moon", "Tram Lines", "Cinnamon", "Blue Hour", "Second Set", "Last Call"]),
        ("North Facing", "Marina Vale", 2020, "Electronic",
         ["North Facing", "Frost Line", "Lantern", "Weathervane", "Cold Open"]),
        ("Small Rooms", "The Quiet Hours", 2017, "Ambient",
         ["Small Rooms", "Hallway", "Attic Light", "Doorframe"]),
        ("Tall Grass", "Juniper Field", 2024, "Indie",
         ["Tall Grass", "Fence Posts", "County Line", "Barn Dance", "Home Again"]),
        ("Okonkwo & Sons", "Okonkwo & Sons", 2022, "Jazz",
         ["Market Day", "Highlife Walk", "Uncle's Radio", "Lagos Rain", "Sunset Drive"]),
        ("Afterglow", "Paper Satellites", 2026, "Electronic",
         ["Afterglow", "Night Mode", "Pixel Dawn", "Soft Reboot", "Cooldown"]),
    ]

    static let albums: [Album] = albumSpecs.enumerated().map { index, spec in
        let albumID = "fixture-album-\(index)"
        let art = "fixture:\(index)"
        let songs = spec.tracks.enumerated().map { trackIndex, title in
            Song(id: "\(albumID)-\(trackIndex)", title: title, artist: spec.artist, album: spec.name,
                 albumId: albumID, duration: 160 + (index * 37 + trackIndex * 53) % 220,
                 trackNumber: trackIndex + 1, discNumber: 1, year: spec.year, coverArtId: art,
                 contentType: "audio/flac", suffix: "flac", transcodedSuffix: nil, transcodedContentType: nil,
                 bitRate: 1011, size: 31_457_280, isStarred: (index + trackIndex) % 4 == 0)
        }
        return Album(id: albumID, name: spec.name, artist: spec.artist, artistId: "fixture-artist-\(spec.artist)",
                     coverArtId: art, songCount: songs.count, duration: songs.reduce(0) { $0 + $1.duration },
                     year: spec.year, genre: spec.genre, isStarred: false, songs: songs)
    }

    static let songs: [Song] = albums.flatMap(\.songs)
    static let starred: [Song] = songs.filter(\.isStarred)

    static let artists: [Artist] = {
        var seen: [String] = []
        for album in albums where !seen.contains(album.artist) { seen.append(album.artist) }
        return seen.map { name in
            let theirs = albums.filter { $0.artist == name }
            return Artist(id: "fixture-artist-\(name)", name: name, albumCount: theirs.count,
                          coverArtId: theirs.first?.coverArtId, albums: theirs)
        }
    }()

    static let playlists: [Playlist] = [
        playlist(id: "fixture-playlist-0", name: "After hours", picks: [2, 9, 17, 30, 41, 44, 51, 60]),
        playlist(id: "fixture-playlist-1", name: "Morning run", picks: [0, 4, 22, 23, 35, 58]),
        playlist(id: "fixture-playlist-2", name: "Focus", picks: [6, 7, 11, 12, 27]),
    ]

    private static func playlist(id: String, name: String, picks: [Int]) -> Playlist {
        let chosen = picks.map { songs[$0 % songs.count] }
        return Playlist(id: id, name: name, songCount: chosen.count, duration: chosen.reduce(0) { $0 + $1.duration },
                        coverArtId: nil, songs: chosen)
    }

    static let lyrics = LyricsData(lines: [
        "Harbour lights are counting down",
        "Every boat is coming home",
        "I left the radio on low",
        "So the tide would know my name",
        "",
        "Salt in the static, salt in the air",
        "Signals drifting everywhere",
        "Hold the line until the morning",
        "Hold the line, I'm almost there",
    ].enumerated().map { LyricsLine(text: $1, startMs: $0 * 6_000) }, isSynced: true)

    static let config = ServerConfig(localURL: "http://192.0.2.10:4533", remoteURL: "https://music.example.com",
                                     username: "demo-listener", authMethod: .password)

    static let certificate = UntrustedCertificate(
        host: "music.example.com",
        fingerprint: "3fa1c2d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90",
        changed: false)

    // Last.fm JSON shapes, as LastFMClient returns them.
    static func lastFMRecent() -> [[String: Any]] {
        songs.prefix(14).enumerated().map { index, song in
            var track: [String: Any] = [
                "name": song.title,
                "artist": ["#text": song.artist],
                "album": ["#text": song.album],
                "image": [["size": "extralarge", "#text": "fixture://\(song.coverArtId ?? "fixture:0")"]],
            ]
            if index == 0 {
                track["@attr"] = ["nowplaying": "true"]
                track["nowplaying"] = "true"
            } else {
                track["date"] = ["#text": "11 Dec 2026, \(String(format: "%02d", 9 - index / 4)):\(String(format: "%02d", (index * 7) % 60))"]
            }
            return track
        }
    }

    static func lastFMTopTracks() -> [[String: Any]] {
        songs.enumerated().filter { $0.offset % 3 == 0 }.prefix(12).enumerated().map { rank, pair in
            ["name": pair.element.title, "artist": ["#text": pair.element.artist], "playcount": "\(140 - rank * 9)",
             "image": [["size": "extralarge", "#text": "fixture://\(pair.element.coverArtId ?? "fixture:0")"]]]
        }
    }

    static func lastFMTopArtists() -> [[String: Any]] {
        artists.enumerated().map { rank, artist in
            ["name": artist.name, "playcount": "\(620 - rank * 61)",
             "image": [["size": "extralarge", "#text": "fixture://\(artist.coverArtId ?? "fixture:0")"]]]
        }
    }

    static func lastFMTopAlbums() -> [[String: Any]] {
        albums.prefix(10).enumerated().map { rank, album in
            ["name": album.name, "artist": ["#text": album.artist], "playcount": "\(310 - rank * 23)",
             "image": [["size": "extralarge", "#text": "fixture://\(album.coverArtId ?? "fixture:0")"]]]
        }
    }

    /// Resolves a `fixture://` artwork URL from the Last.fm fixtures.
    static func artwork(for url: URL?, size: Int) -> NSImage? {
        guard let url, url.scheme == "fixture" else { return nil }
        return artwork(for: url.absoluteString.replacingOccurrences(of: "fixture://", with: ""), size: size)
    }

    /// What a server search for `query` returns, matched like Navidrome does (case-insensitive contains).
    static func search(_ query: String) -> SearchResult {
        SearchResult(artists: artists.filter { $0.name.localizedCaseInsensitiveContains(query) },
                     albums: albums.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query) },
                     songs: songs.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query) }.prefix(8).map { $0 })
    }

    struct StatsFailure: LocalizedError {
        var errorDescription: String? { "The request timed out." }
    }
}

// MARK: - Driver

/// Runs every scenario in light and dark, saving one PNG per window, then quits.
@MainActor
final class SnapshotDriver {
    static let shared = SnapshotDriver()
    private var started = false

    func start(openWindow: OpenWindowAction, openSettings: OpenSettingsAction) {
        NSLog("[snapshot] start requested, active=\(SnapshotMode.isActive)")
        guard SnapshotMode.isActive, !started, let output = SnapshotMode.outputDirectory else { return }
        started = true
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: SnapshotMode.scratchDirectory, withIntermediateDirectories: true)
        Task { await run(output: output, openWindow: openWindow, openSettings: openSettings) }
    }

    private func run(output: URL, openWindow: OpenWindowAction, openSettings: OpenSettingsAction) async {
        try? await Task.sleep(for: .seconds(1))
        let scenarios = SnapshotScenario.allCases.filter { SnapshotMode.onlyScenarios?.contains($0.rawValue) ?? true }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: appearance)
            let suffix = appearance == .aqua ? "light" : "dark"
            for scenario in scenarios {
                await apply(scenario)
                let file = output.appendingPathComponent("\(scenario.rawValue)-\(suffix).png")
                NSLog("[snapshot] \(scenario.rawValue) \(suffix)")
                switch scenario.window {
                case .main:
                    try? await Task.sleep(for: .milliseconds(1500))
                    if let window = MainWindow.shared.window { save(captureWithSheets(window), to: file) }
                case .settings:
                    openSettings()
                    try? await Task.sleep(for: .milliseconds(1500))
                    if let window = settingsWindow() {
                        save(captureWithSheets(window), to: file)
                        window.close()
                    }
                case .about:
                    openWindow(id: AboutWindow.id)
                    try? await Task.sleep(for: .milliseconds(1200))
                    if let window = NSApp.windows.first(where: { $0.title == "About Lune" && $0.isVisible }) {
                        save(captureWithSheets(window), to: file)
                        window.close()
                    }
                case .menuBar, .pip:
                    let panel = panelWindow(for: scenario)
                    try? await Task.sleep(for: .milliseconds(1200))
                    save(panel.contentView.flatMap(capture), to: file)
                    panel.orderOut(nil)
                }
            }
        }
        writeMenus(to: output.appendingPathComponent("menus.txt"))
        try? FileManager.default.removeItem(at: SnapshotMode.scratchDirectory)
        NSApp.terminate(nil)
    }

    /// The menu bar can't be captured as an image (it isn't part of any window this process
    /// draws), so its structure is written out as text: every menu, item and key equivalent.
    private func writeMenus(to url: URL) {
        guard let main = NSApp.mainMenu else { return }
        var lines: [String] = []
        func walk(_ menu: NSMenu, depth: Int) {
            for item in menu.items {
                if item.isSeparatorItem { lines.append(String(repeating: "  ", count: depth) + "—"); continue }
                var key = ""
                if !item.keyEquivalent.isEmpty {
                    let m = item.keyEquivalentModifierMask
                    key = (m.contains(.control) ? "Ctrl-" : "") + (m.contains(.option) ? "Opt-" : "")
                        + (m.contains(.shift) ? "Shift-" : "") + (m.contains(.command) ? "Cmd-" : "")
                        + Self.keyName(item.keyEquivalent)
                }
                lines.append(String(repeating: "  ", count: depth) + item.title + (key.isEmpty ? "" : "    [\(key)]"))
                if let sub = item.submenu { walk(sub, depth: depth + 1) }
            }
        }
        walk(main, depth: 0)
        try? lines.joined(separator: "\n").appending("\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func keyName(_ key: String) -> String {
        switch key.unicodeScalars.first.map({ Int($0.value) }) {
        case 0x20: "Space"
        case NSUpArrowFunctionKey: "Up"
        case NSDownArrowFunctionKey: "Down"
        case NSLeftArrowFunctionKey: "Left"
        case NSRightArrowFunctionKey: "Right"
        default: key.uppercased()
        }
    }

    func applyForTesting(_ scenario: SnapshotScenario) async { await apply(scenario) }

    private func apply(_ scenario: SnapshotScenario) async {
        let library = LibraryStore.shared
        let player = PlayerEngine.shared
        let defaults = UserDefaults.standard

        // Volatile values only: nothing is written to disk.
        var argumentDefaults: [String: Any] = [
            "localFormat": "", "remoteFormat": "opus", "localBitrate": 0, "remoteBitrate": 192,
            "cacheSizeGB": 5, "menuBarEnabled": true, "pipHidesMainWindow": false, "lastfmEnabled": false,
        ]
        switch scenario {
        case .lastfmConnected, .stats, .statsTracks, .statsArtists, .statsAlbums, .statsEmpty, .statsError:
            argumentDefaults["lastfmUsername"] = "demo-listener"
            argumentDefaults["lastfmEnabled"] = true
        default:
            argumentDefaults["lastfmUsername"] = ""
        }
        defaults.setVolatileDomain(argumentDefaults, forName: UserDefaults.argumentDomain)

        library.serverConfig = scenario.needsServer ? SnapshotFixtures.config : nil
        library.isLoading = scenario == .loading
        library.artists = SnapshotFixtures.artists
        library.albums = SnapshotFixtures.albums
        library.songs = scenario == .loading ? [] : SnapshotFixtures.songs
        library.starredSongs = scenario == .favoritesEmpty ? [] : SnapshotFixtures.starred
        library.playlists = SnapshotFixtures.playlists

        if scenario == .idle || !scenario.needsServer {
            player.snapshotLoad(queue: [], index: -1, isPlaying: false, position: 0, lyrics: nil)
        } else if scenario == .queueEmpty {
            player.snapshotLoad(queue: [], index: -1, isPlaying: false, position: 0, lyrics: nil)
        } else {
            let queue = Array(SnapshotFixtures.albums[0].songs) + Array(SnapshotFixtures.albums[4].songs.prefix(4))
            player.snapshotLoad(queue: queue, index: 1, isPlaying: scenario.isPlaying, position: 74,
                                lyrics: scenario == .noLyrics ? LyricsData(lines: [], isSynced: false) : SnapshotFixtures.lyrics)
        }

        SnapshotState.shared.scenario = scenario
        try? await Task.sleep(for: .milliseconds(200))
        if let window = MainWindow.shared.window {
            window.setContentSize(NSSize(width: 1100, height: 720))
        }
    }

    private func settingsWindow() -> NSWindow? {
        NSApp.windows.first { window in
            window.isVisible && window !== MainWindow.shared.window && window.title != "About Lune"
                && window.styleMask.contains(.titled) && !(window is NSPanel)
        }
    }

    private var panels: [SnapshotWindow: NSWindow] = [:]

    private func panelWindow(for scenario: SnapshotScenario) -> NSWindow {
        let content: AnyView
        let size: NSSize
        switch scenario.window {
        case .pip:
            content = AnyView(PiPContentView(onClose: {}).padding(20))
            size = NSSize(width: 340, height: 140)
        default:
            content = AnyView(MenuBarPlayerView())
            size = NSSize(width: 280, height: 220)
        }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .windowBackgroundColor
        let host = NSHostingView(rootView: content
            .environment(PlayerEngine.shared)
            .environment(LibraryStore.shared)
            .luneWindowStyle()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor)))
        window.contentView = host
        let fitting = host.fittingSize
        window.setContentSize(NSSize(width: max(size.width, fitting.width), height: max(fitting.height, 60)))
        window.setFrameOrigin(NSPoint(x: 40, y: 40))
        window.orderFront(nil)
        return window
    }

    // MARK: Capture

    private func capture(_ view: NSView) -> NSBitmapImageRep? {
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        view.cacheDisplay(in: bounds, to: rep)
        return rep
    }

    /// `LUNE_SNAPSHOT_DUMP=1` prints the window's view tree, for finding views the capture misses.
    private func dump(_ view: NSView, depth: Int) {
        guard depth < 14 else { return }
        let line = String(repeating: "  ", count: depth) + "\(type(of: view)) \(view.frame) hidden=\(view.isHidden) alpha=\(view.alphaValue) layer=\(view.layer.map { String(describing: type(of: $0)) } ?? "-")\n"
        FileHandle.standardError.write(Data(line.utf8))
        for sub in view.subviews { dump(sub, depth: depth + 1) }
    }

    /// `cacheDisplay` draws a Liquid Glass pane as an empty plate, so the sidebar's own
    /// SwiftUI view is rendered again in a plain window of the same size and drawn in its place.
    private func drawingSidebar(of root: NSView, over base: NSBitmapImageRep) -> NSBitmapImageRep {
        func sidebarHost(in view: NSView) -> NSView? {
            let name = String(describing: type(of: view))
            if name.hasPrefix("NSHostingView"), name.contains("Sidebar") { return view }
            for sub in view.subviews { if let found = sidebarHost(in: sub) { return found } }
            return nil
        }
        guard let host = sidebarHost(in: root), !host.isHiddenOrHasHiddenAncestor,
              let scenario = SnapshotState.shared.scenario, !scenario.coversWindow else { return base }
        var rect = host.convert(host.bounds, to: root)
        if root.isFlipped { rect.origin.y = root.bounds.height - rect.maxY }
        // A sidebar host taller than the window would be drawn shifted, so keep it inside the window.
        rect = rect.intersection(root.bounds)

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: rect.size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSApp.appearance
        let isDark = NSApp.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let view = NSHostingView(rootView: SidebarView(selection: .constant(scenario.sidebarItem))
            .environment(PlayerEngine.shared)
            .environment(LibraryStore.shared)
            .luneWindowStyle()
            // This borderless window doesn't pass its appearance to SwiftUI in time.
            .environment(\.colorScheme, isDark ? .dark : .light)
            .frame(width: rect.width, height: rect.height)
            .background(Color(nsColor: .windowBackgroundColor)))
        window.contentView = view
        window.setFrameOrigin(NSPoint(x: 40, y: 40))
        window.orderFront(nil)
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let rep = capture(view)
        window.orderOut(nil)
        guard let rep else { return base }

        let size = root.bounds.size
        let image = NSImage(size: size)
        image.lockFocus()
        base.draw(in: NSRect(origin: .zero, size: size))
        rep.draw(in: rect)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let out = NSBitmapImageRep(data: tiff) else { return base }
        return out
    }

    /// The window with its title bar and toolbar, plus any sheet drawn over it.
    private func captureWithSheets(_ window: NSWindow) -> NSBitmapImageRep? {
        guard let frameView = window.contentView?.superview ?? window.contentView,
              let flat = capture(frameView) else { return nil }
        if ProcessInfo.processInfo.environment["LUNE_SNAPSHOT_DUMP"] != nil { dump(frameView, depth: 0) }
        let base = drawingSidebar(of: frameView, over: flat)
        guard let sheet = window.attachedSheet ?? window.sheets.first,
              let sheetRep = (sheet.contentView?.superview).flatMap(capture) else { return base }

        let size = window.frame.size
        let image = NSImage(size: size)
        image.lockFocus()
        base.draw(in: NSRect(origin: .zero, size: size))
        NSColor.black.withAlphaComponent(0.12).setFill()
        NSRect(origin: .zero, size: size).fill(using: .sourceOver)
        let origin = NSPoint(x: sheet.frame.minX - window.frame.minX, y: sheet.frame.minY - window.frame.minY)
        sheetRep.draw(in: NSRect(origin: origin, size: sheet.frame.size))
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation else { return base }
        return NSBitmapImageRep(data: tiff)
    }

    /// Saves at 1x, so the screenshots stay small enough to keep in the repository.
    private func save(_ rep: NSBitmapImageRep?, to url: URL) {
        guard let rep else { return }
        let size = rep.size
        guard let scaled = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        scaled.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: scaled)
        NSGraphicsContext.current?.imageInterpolation = .high
        rep.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        try? scaled.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// Rebuilds the main window for each scenario and starts the driver.
struct SnapshotHostModifier: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    func body(content: Content) -> some View {
        if SnapshotMode.isActive {
            content
                .id(SnapshotState.shared.scenario?.rawValue ?? "")
                .onAppear { SnapshotDriver.shared.start(openWindow: openWindow, openSettings: openSettings) }
        } else {
            content
        }
    }
}
#else
import SwiftUI

struct SnapshotHostModifier: ViewModifier {
    func body(content: Content) -> some View { content }
}
#endif
