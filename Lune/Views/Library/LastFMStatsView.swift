import SwiftUI

/// The four Last.fm lists, in tab order. Raw values match `SnapshotScenario.statsTab`.
enum LastFMStatsKind: Int, CaseIterable, Hashable {
    case recent, tracks, artists, albums

    var label: String {
        switch self {
        case .recent: return "Recent"
        case .tracks: return "Tracks"
        case .artists: return "Artists"
        case .albums: return "Albums"
        }
    }

    var emptyTitle: String {
        self == .recent ? "No scrobbles yet" : "Nothing for this period"
    }

    var emptyMessage: String {
        self == .recent
            ? "Songs you play show up here once Last.fm records them."
            : "Last.fm has no plays for this period. Try a longer one."
    }
}

struct LastFMStatsView: View {
    @Environment(\.openSettings) private var openSettings
    @State private var kind: LastFMStatsKind = .recent
    @State private var period: LastFMPeriod = .month
    /// Whether a Last.fm session is stored; nil until the client actor has answered.
    @State private var hasSession: Bool?
    /// Written when Last.fm connects and cleared when it disconnects, so watching it refreshes
    /// this page after a change in Settings (the session key itself is in the Keychain).
    @AppStorage("lastfmUsername") private var lastfmUsername = ""

    private var isConnected: Bool? {
        #if DEBUG
        if SnapshotMode.isActive { return true }
        #endif
        return hasSession
    }

    var body: some View {
        Group {
            if isConnected == nil {
                LibraryPage(title: "Last.fm") { EmptyView() } content: { SkeletonRows(count: 6) }
            } else if isConnected == true {
                LibraryPage(title: "Last.fm", subtitle: "Your listening history and top plays.") {
                    HStack(spacing: 16) {
                        LuneSegmented(options: LastFMStatsKind.allCases.map { ($0.label, $0) }, selection: $kind)
                            .fixedSize()
                        Spacer()
                        if kind != .recent {
                            Menu {
                                Picker("Period", selection: $period) {
                                    ForEach(LastFMPeriod.allCases, id: \.self) { Text($0.label).tag($0) }
                                }
                                .pickerStyle(.inline)
                            } label: {
                                LuneMenuLabel(title: "Period: \(period.label)", systemImage: "calendar")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }
                } content: {
                    LastFMStatsList(kind: kind, period: period)
                        .id(kind)
                }
            } else {
                LibraryPage(title: "Last.fm") {
                    EmptyView()
                } content: {
                    LuneMessageView(title: "Connect Last.fm",
                                    message: "Sign in to Last.fm in Settings to see your scrobbles and top plays here.",
                                    systemImage: "dot.radiowaves.left.and.right",
                                    actionTitle: "Open Settings") { openSettings() }
                }
            }
        }
        .task(id: lastfmUsername) {
            #if DEBUG
            if SnapshotMode.isActive { return }
            #endif
            hasSession = await LastFMClient.shared.sessionKey != nil
        }
        #if DEBUG
        .onAppear {
            if let tab = SnapshotState.current?.statsTab, let snapshotKind = LastFMStatsKind(rawValue: tab) {
                kind = snapshotKind
            }
        }
        #endif
    }
}

/// Keys a load: a new list, a new period or a Retry tap cancels the running load and starts another.
private struct LoadKey: Hashable {
    let kind: LastFMStatsKind
    let period: LastFMPeriod
    let attempt: Int
}

/// One ranked list. Loading, empty and error are three separate states, so a refused call is
/// never mistaken for an empty history.
private struct LastFMStatsList: View {
    let kind: LastFMStatsKind
    let period: LastFMPeriod
    @State private var entries: [LastFMEntry] = []
    @State private var isLoading = true
    @State private var loadError: Error?
    @State private var attempt = 0

    var body: some View {
        Group {
            if isLoading {
                SkeletonRows(count: 10)
            } else if let loadError {
                LastFMLoadErrorView(error: loadError) { attempt += 1 }
            } else if entries.isEmpty {
                LuneMessageView(title: kind.emptyTitle, message: kind.emptyMessage, systemImage: "chart.bar")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        LastFMEntryRow(entry: entry, showsRank: kind != .recent)
                    }
                }
            }
        }
        .task(id: LoadKey(kind: kind, period: period, attempt: attempt)) {
            await load()
        }
    }

    private func load() async {
        #if DEBUG
        if let scenario = SnapshotState.current {
            loadError = scenario == .statsError ? SnapshotFixtures.StatsFailure() : nil
            let raw: [[String: Any]]
            switch kind {
            case .recent: raw = SnapshotFixtures.lastFMRecent()
            case .tracks: raw = SnapshotFixtures.lastFMTopTracks()
            case .artists: raw = SnapshotFixtures.lastFMTopArtists()
            case .albums: raw = SnapshotFixtures.lastFMTopAlbums()
            }
            entries = scenario == .statsEmpty || scenario == .statsError ? [] : LastFMEntry.parse(raw, kind: kind)
            isLoading = false
            return
        }
        #endif
        isLoading = true
        do {
            let raw: [[String: Any]]
            switch kind {
            case .recent: raw = try await LastFMClient.shared.getRecentTracks(limit: 50)
            case .tracks: raw = try await LastFMClient.shared.getTopTracks(period: period, limit: 50)
            case .artists: raw = try await LastFMClient.shared.getTopArtists(period: period, limit: 50)
            case .albums: raw = try await LastFMClient.shared.getTopAlbums(period: period, limit: 50)
            }
            guard !Task.isCancelled else { return }
            entries = LastFMEntry.parse(raw, kind: kind)
            loadError = nil
        } catch {
            // A cancelled load (period changed, tab left) is not a failure; the new load owns the state.
            if Task.isCancelled { return }
            loadError = error
            print("[Last.fm] Failed to load \(kind.label.lowercased()): \(error)")
        }
        isLoading = false
    }
}

/// A Last.fm row, parsed once from the API's dictionaries.
struct LastFMEntry: Identifiable {
    enum Lookup {
        /// Find the album in the library. `fallback` is tried when the full query finds nothing.
        case album(query: String, fallback: String?)
        case artist(String)
    }

    let id: Int
    let title: String
    let detail: String?
    let meta: String?
    let imageURL: URL?
    let isNowPlaying: Bool
    let isArtist: Bool
    let lookup: Lookup

    static func parse(_ raw: [[String: Any]], kind: LastFMStatsKind) -> [LastFMEntry] {
        raw.enumerated().map { index, item in
            let name = (item["name"] as? String) ?? "Unknown"
            let artist = artistName(item)
            let plays = Int((item["playcount"] as? String) ?? "") .map { $0 == 1 ? "1 play" : "\($0) plays" }
            switch kind {
            case .recent:
                let date = (item["date"] as? [String: Any])?["#text"] as? String
                let nowPlaying = index == 0 && item["nowplaying"] != nil
                return LastFMEntry(id: index, title: name, detail: artist ?? "Unknown artist",
                                   meta: nowPlaying ? "Now playing" : date,
                                   imageURL: imageURL(item), isNowPlaying: nowPlaying, isArtist: false,
                                   lookup: .album(query: "\(name) \(artist ?? "Unknown")", fallback: artist == nil ? name : nil))
            case .tracks, .albums:
                return LastFMEntry(id: index, title: name, detail: artist, meta: plays,
                                   imageURL: imageURL(item), isNowPlaying: false, isArtist: false,
                                   lookup: .album(query: "\(name) \(artist ?? "Unknown")", fallback: artist == nil ? name : nil))
            case .artists:
                return LastFMEntry(id: index, title: name, detail: nil, meta: plays,
                                   imageURL: imageURL(item), isNowPlaying: false, isArtist: true,
                                   lookup: .artist(name))
            }
        }
    }

    private static func artistName(_ item: [String: Any]) -> String? {
        guard let artist = item["artist"] as? [String: Any] else { return nil }
        let name = (artist["#text"] as? String) ?? (artist["name"] as? String)
        return name?.isEmpty == false ? name : nil
    }

    private static func imageURL(_ item: [String: Any]) -> URL? {
        guard let images = item["image"] as? [[String: Any]] else { return nil }
        for size in ["extralarge", "large", "medium", "small"] {
            if let match = images.first(where: { $0["size"] as? String == size }),
               let url = match["#text"] as? String, !url.isEmpty {
                return URL(string: url)
            }
        }
        return nil
    }
}

/// One roomy row: rank, artwork, name, one detail line and plays. When the library has a
/// match, selecting the row opens it in the drawer.
private struct LastFMEntryRow: View {
    let entry: LastFMEntry
    let showsRank: Bool
    @Environment(DrawerModel.self) private var drawer
    @State private var route: DrawerRoute?

    var body: some View {
        Button {
            if let route { drawer.open(route) }
        } label: {
            HStack(spacing: 14) {
                if showsRank {
                    Text("\(entry.id + 1)")
                        .font(LuneFont.title)
                        .monospacedDigit()
                        .foregroundStyle(LuneColor.inkMuted)
                        .frame(width: 30, alignment: .trailing)
                }
                RemoteArtwork(url: entry.imageURL,
                              cornerRadius: entry.isArtist ? 22 : LuneMetric.radiusSmall,
                              placeholderSymbol: entry.isArtist ? "music.mic" : "music.note")
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(LuneFont.bodyStrong)
                        .lineLimit(1)
                    if let detail = entry.detail {
                        Text(detail)
                            .font(LuneFont.meta)
                            .foregroundStyle(LuneColor.inkMuted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                if let meta = entry.meta {
                    HStack(spacing: 6) {
                        if entry.isNowPlaying {
                            Image(systemName: "waveform").accessibilityHidden(true)
                        }
                        Text(meta)
                    }
                    .font(entry.isNowPlaying ? LuneFont.metaStrong : LuneFont.meta)
                    .foregroundStyle(entry.isNowPlaying ? LuneColor.ink : LuneColor.inkMuted)
                    .monospacedDigit()
                }
                if route != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LuneColor.inkMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .drawerOpener(route)
        .disabled(route == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(route == nil ? "Not in your library" : "Opens it from your library")
        // Keyed by content: a reused row must not keep the previous result's destination.
        .task(id: "\(entry.id)|\(entry.title)|\(entry.detail ?? "")") {
            route = nil
            route = await resolve()
        }
    }

    private func resolve() async -> DrawerRoute? {
        #if DEBUG
        if SnapshotMode.isActive { return nil }
        #endif
        do {
            switch entry.lookup {
            case .artist(let name):
                return try await LibraryMatcher.shared.search(query: name).artists.first.map { .artist($0) }
            case .album(let query, let fallback):
                var result = try await LibraryMatcher.shared.search(query: query)
                if result.albums.isEmpty, let fallback {
                    result = try await LibraryMatcher.shared.search(query: fallback)
                }
                return result.albums.first.map { .album($0) }
            }
        } catch {
            if !Task.isCancelled { print("[Last.fm] Library lookup failed for \(entry.title): \(error)") }
            return nil
        }
    }
}

/// Looks things up in the library for the Last.fm rows. Results are cached and identical
/// in-flight queries share one request, so 50 rows (and repeated tracks) don't each hit the server.
actor LibraryMatcher {
    static let shared = LibraryMatcher()

    private var cache: [String: SearchResult] = [:]
    private var inFlight: [String: Task<SearchResult, Error>] = [:]
    private static let maxCached = 300

    func search(query: String) async throws -> SearchResult {
        let key = query.lowercased()
        if let hit = cache[key] { return hit }
        if let running = inFlight[key] { return try await running.value }

        let task = Task { try await SubsonicClient.shared.search(query: query) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        let result = try await task.value
        if cache.count >= Self.maxCached { cache.removeAll() }
        cache[key] = result
        return result
    }
}

// MARK: - Load Error

/// Shown in place of a list when its Last.fm request failed. Last.fm's own refusals
/// (`apiError`) read as "unavailable"; anything else (network, decoding, not signed in)
/// reads as a generic load failure.
struct LastFMLoadErrorView: View {
    let error: Error
    let retry: () -> Void

    private var title: String {
        if case LastFMError.apiError = error {
            return "Last.fm stats are unavailable right now"
        }
        return "Couldn't load from Last.fm"
    }

    private var detail: String {
        if case LastFMError.apiError(_, let message) = error {
            return message
        }
        return error.localizedDescription
    }

    var body: some View {
        LuneMessageView(title: title, message: detail, systemImage: "exclamationmark.triangle",
                        actionTitle: "Try again", action: retry)
    }
}
