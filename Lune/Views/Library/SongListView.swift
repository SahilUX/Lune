import SwiftUI

struct SongListView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @State private var searchText = ""
    @State private var sortOrder = SongSortOrder.title

    /// The filtered, sorted list. Computed when its inputs change, not on every render:
    /// sorting a big library on each body evaluation made the view stall.
    @State private var songs: [Song] = []

    private struct Inputs: Equatable {
        var count: Int
        var firstID: String?
        var lastID: String?
        var search: String
        var sort: SongSortOrder
    }

    private var inputs: Inputs {
        Inputs(count: library.songs.count, firstID: library.songs.first?.id, lastID: library.songs.last?.id,
               search: searchText, sort: sortOrder)
    }

    private func recompute() {
        var result = library.songs
        if !searchText.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(searchText) ||
                $0.artist.localizedCaseInsensitiveContains(searchText)
            }
        }
        songs = SongSortOrder.sorted(result, by: sortOrder)
    }

    private var subtitle: String? {
        if library.error != nil && library.songs.isEmpty { return nil }
        if library.isLoading && library.songs.isEmpty { return "Loading your library" }
        return library.songs.count == 1 ? "1 song" : "\(library.songs.count) songs"
    }

    var body: some View {
        LibraryPage(title: "Songs", subtitle: subtitle) {
            HStack(spacing: 10) {
                LuneSearchField(prompt: "Search songs", text: $searchText)
                SongSortMenu(sortOrder: $sortOrder)
                Button {
                    player.play(songs: songs, startingAt: 0)
                } label: {
                    Label("Play all", systemImage: "play.fill")
                }
                .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                .fixedSize()
                .disabled(songs.isEmpty)
            }
        } content: {
            if songs.isEmpty && library.isLoading {
                SkeletonRows(count: 10)
            } else if library.songs.isEmpty, let error = library.error {
                LibraryLoadErrorView(message: error)
            } else if songs.isEmpty {
                LibraryEmptyLine(text: searchText.isEmpty ? "No songs on this server yet." : "No songs match that search.",
                                 systemImage: "music.note", title: "No songs")
            } else {
                LazyVStack(spacing: 4) {
                    ForEach(songs) { song in
                        SongRow(song: song, showAlbum: true, collection: songs)
                    }
                }
            }
        } barAction: {
            Button {
                var shuffled = library.songs
                shuffled.shuffle()
                player.play(songs: shuffled, startingAt: 0)
            } label: {
                Image(systemName: "shuffle")
            }
            .buttonStyle(LuneCircleButtonStyle())
            .disabled(library.songs.isEmpty)
            .accessibilityLabel("Shuffle all")
            .help("Shuffle all songs")
        }
        .task(id: inputs) {
            // Let typing settle before re-filtering a large library.
            if !searchText.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            recompute()
        }
    }
}

/// One roomy row per song: title, one line of detail, duration, and favourite state. The other
/// commands (play now, add to queue, add to a playlist) are in the row's menu and on right-click.
struct SongRow: View {
    let song: Song
    var showAlbum: Bool = true
    /// The list this row is shown in, in display order. Tapping the row plays it from here,
    /// so the queue is the album/playlist on screen rather than just this one song.
    var collection: [Song]? = nil
    /// The number in the leading column. Albums show the track number; a playlist passes the
    /// row's position, which stays distinct when the same song is in it twice.
    var number: Int? = nil
    /// This row's index in `collection`, for lists that can hold the same song more than once.
    var position: Int? = nil
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @Environment(\.isInDrawer) private var isInDrawer
    @State private var isHovered = false
    /// The favorite state after a toggle here, until the list reloads with the server's value.
    @State private var starredOverride: Bool?

    private var isStarred: Bool { starredOverride ?? song.isStarred }

    var isPlaying: Bool { player.currentSongID == song.id }

    private var detail: String {
        showAlbum ? "\(song.artist) · \(song.album)" : song.artist
    }

    var body: some View {
        LuneRowContent(name: song.title, detail: detail, value: song.formattedDuration, accessory: .none) {
            leading
        } trailing: {
            // Rule 1e.2: no inline actions. A favorite shows as a small mark; toggling lives in the menu.
            if isStarred {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(LuneColor.inkMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous)
                .fill(isHovered ? LuneColor.fill : .clear)
        )
        .padding(.horizontal, -8)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { playFromHere() }
        .contextMenu { commands }
        // A change made elsewhere (the player's heart, Command-D) wins over a local toggle.
        .onChange(of: song.isStarred) { _, _ in starredOverride = nil }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isStarred ? "\(song.title), \(detail), favorite" : "\(song.title), \(detail)")
        .accessibilityAddTraits(isPlaying ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Play") { playFromHere() }
        .accessibilityAction(named: "Add to Queue") { player.enqueue(songs: [song]) }
        .accessibilityAction(named: isStarred ? "Remove from Favorites" : "Add to Favorites") { toggleFavorite() }
    }

    @ViewBuilder
    private var leading: some View {
        if isPlaying {
            Image(systemName: "waveform")
                .font(.system(size: 17, weight: .semibold))
                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                .foregroundStyle(LuneColor.ink)
                .frame(width: 40, height: 40)
                .accessibilityLabel("Now playing")
        } else if showAlbum {
            AsyncArtwork(coverArtId: song.coverArtId, size: 120, cornerRadius: 12)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
        } else {
            Text((number ?? song.trackNumber).map(String.init) ?? "·")
                .font(LuneFont.detail)
                .foregroundStyle(LuneColor.inkMuted)
                .monospacedDigit()
                .frame(width: 40, height: 40)
        }
    }

    private func toggleFavorite() {
        let id = song.id
        let wasStarred = isStarred
        starredOverride = !wasStarred
        Task {
            do {
                if wasStarred {
                    try await SubsonicClient.shared.unstar(id: id)
                } else {
                    try await SubsonicClient.shared.star(id: id)
                }
                await library.refreshStarred()
            } catch {
                starredOverride = nil
            }
        }
    }

    @ViewBuilder
    private var commands: some View {
        Button("Play Now") { playFromHere() }
        Button("Add to Queue") { player.enqueue(songs: [song]) }
        Button(isStarred ? "Remove from Favorites" : "Add to Favorites") { toggleFavorite() }
        if album != nil || artist != nil {
            Divider()
            if let album {
                Button("Show Album") { drawer.show(.album(album), fromDrawer: isInDrawer) }
            }
            if let artist {
                Button("Show Artist") { drawer.show(.artist(artist), fromDrawer: isInDrawer) }
            }
        }
        if !library.playlists.isEmpty {
            Divider()
            Menu("Add to Playlist") {
                ForEach(library.playlists) { playlist in
                    Button(playlist.name) {
                        Task {
                            try? await SubsonicClient.shared.updatePlaylist(id: playlist.id, songIdsToAdd: [song.id])
                        }
                    }
                }
            }
        }
    }

    /// The song's album and artist in the library, for Show Album and Show Artist. The album
    /// the drawer already shows isn't offered again.
    private var album: Album? {
        guard let album = library.albums.first(where: { $0.id == song.albumId }),
              drawer.top != .album(album) else { return nil }
        return album
    }

    private var artist: Artist? {
        guard let artist = library.artists.first(where: { $0.name == song.artist }),
              drawer.top != .artist(artist) else { return nil }
        return artist
    }

    private func playFromHere() {
        if let collection, let position, collection.indices.contains(position), collection[position].id == song.id {
            player.play(songs: collection, startingAt: position)
        } else if let collection, let index = collection.firstIndex(where: { $0.id == song.id }) {
            player.play(songs: collection, startingAt: index)
        } else {
            player.play(song: song)
        }
    }
}
