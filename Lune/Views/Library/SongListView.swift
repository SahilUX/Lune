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

    private var subtitle: String {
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
            } else if songs.isEmpty {
                LibraryEmptyLine(text: searchText.isEmpty ? "No songs on this server yet." : "No songs match that search.")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(songs) { song in
                        SongRow(song: song, showAlbum: true, collection: songs)
                    }
                }
            }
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

    var isPlaying: Bool { player.currentSongID == song.id }

    private var detail: String {
        showAlbum ? "\(song.artist) · \(song.album)" : song.artist
    }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if isPlaying {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                        .foregroundStyle(LuneColor.ink)
                        .accessibilityLabel("Now playing")
                } else {
                    Text((number ?? song.trackNumber).map(String.init) ?? "·")
                        .foregroundStyle(LuneColor.inkMuted)
                        .monospacedDigit()
                }
            }
            .font(LuneFont.meta)
            .frame(width: 22, alignment: .trailing)

            AsyncArtwork(coverArtId: song.coverArtId, size: 120)
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(isPlaying ? LuneFont.bodyStrong : LuneFont.body)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(1)
                Text(detail)
                    .font(LuneFont.meta)
                    .foregroundStyle(LuneColor.inkMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            Text(song.formattedDuration)
                .font(LuneFont.meta)
                .foregroundStyle(LuneColor.inkMuted)
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)

            // A list row carries no inline actions (brand rule 1e.2): the heart shows as a mark when the
            // song is a favorite and becomes a toggle on hover. The rest live in the context menu.
            HeartButton(song: song)
                .frame(width: 28, height: 28)
                .opacity(song.isStarred || isHovered ? 1 : 0)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                .fill(isHovered ? LuneColor.fill : .clear)
        )
        .padding(.horizontal, -8)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { playFromHere() }
        .contextMenu { commands }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPlaying ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Play") { playFromHere() }
        .accessibilityAction(named: "Add to Queue") { player.enqueue(songs: [song]) }
    }

    @ViewBuilder
    private var commands: some View {
        Button("Play Now") { playFromHere() }
        Button("Add to Queue") { player.enqueue(songs: [song]) }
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
