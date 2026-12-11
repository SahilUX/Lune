import SwiftUI

struct PlaylistListView: View {
    @Environment(LibraryStore.self) private var library
    @State private var isCreating = false
    @State private var newName = ""

    var body: some View {
        List {
            if library.playlists.isEmpty && library.isLoading {
                SkeletonRows(count: 5)
            } else {
                ForEach(library.playlists) { playlist in
                    NavigationLink(value: playlist) {
                        HStack(spacing: 10) {
                            if let coverArtId = playlist.coverArtId {
                                AsyncArtwork(coverArtId: coverArtId, size: 80, cornerRadius: 6)
                                    .frame(width: 36, height: 36)
                            } else {
                                CompositePlaylistArt(songs: playlist.songs)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                Text("\(playlist.songCount) songs")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                        .id(playlist.id)
                    }
                }
                .onDelete { offsets in
                    Task {
                        for i in offsets {
                            try? await SubsonicClient.shared.deletePlaylist(id: library.playlists[i].id)
                        }
                        await library.refreshPlaylists()
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Playlists")
        .navigationDestination(for: Playlist.self) { PlaylistDetailView(playlistId: $0.id) }
        .toolbar {
            ToolbarItem {
                Button { newName = ""; isCreating = true } label: { Image(systemName: "plus") }
                    .help("New Playlist")
            }
        }
        .alert("New Playlist", isPresented: $isCreating) {
            TextField("Name", text: $newName)
            Button("Create") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                Task {
                    try? await SubsonicClient.shared.createPlaylist(name: name)
                    await library.refreshPlaylists()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// A playlist from the sidebar, shown in the detail drawer over the collection. Server order by
/// default, with view-only sorting; Lune has no track reordering for playlists. Rows are numbered
/// by position in the order shown, so a song that is in the playlist twice gets two numbers.
struct PlaylistDetailView: View {
    let playlistId: String
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var playlist: Playlist?
    @State private var loadFailed = false
    @State private var sortOrder: SongSortOrder? = nil  // nil = server order

    private var displaySongs: [Song] {
        guard let playlist else { return [] }
        guard let sort = sortOrder else { return playlist.songs }
        return SongSortOrder.sorted(playlist.songs, by: sort)
    }

    /// The sidebar's name for this playlist, so the title is right while it loads.
    private var name: String {
        playlist?.name ?? library.playlists.first { $0.id == playlistId }?.name ?? "Playlist"
    }

    var body: some View {
        Group {
            if let playlist {
                loaded(playlist)
            } else if loadFailed {
                LibraryPage(title: name) {
                    EmptyView()
                } content: {
                    LuneMessageView(
                        title: "Couldn't load this playlist",
                        message: "Lune couldn't reach your server. Check your connection, then try again.",
                        systemImage: "exclamationmark.triangle",
                        actionTitle: "Try again") { loadFailed = false }
                }
            } else {
                LibraryPage(title: name, subtitle: "Loading") {
                    EmptyView()
                } content: {
                    SkeletonRows(count: 10)
                }
            }
        }
        .task(id: "\(playlistId)-\(loadFailed)") {
            guard !loadFailed else { return }
            #if DEBUG
            if let scenario = SnapshotState.current {
                if scenario == .playlistError { loadFailed = true } else {
                    playlist = SnapshotFixtures.playlists.first { $0.id == playlistId }
                }
                return
            }
            #endif
            do {
                playlist = try await SubsonicClient.shared.getPlaylist(id: playlistId)
            } catch {
                if !Task.isCancelled { loadFailed = true }
            }
        }
    }

    private func loaded(_ playlist: Playlist) -> some View {
        let songs = displaySongs
        let minutes = max(1, playlist.duration / 60)
        return ScrollView {
            VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                HStack(alignment: .bottom, spacing: 24) {
                    Group {
                        if let coverArtId = playlist.coverArtId {
                            AsyncArtwork(coverArtId: coverArtId, size: 400)
                        } else {
                            CoverMosaic(coverArtIds: playlist.songs.map(\.coverArtId))
                        }
                    }
                    .frame(width: 160, height: 160)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 14) {
                        LunePageHeader(title: playlist.name,
                                       subtitle: "\(playlist.songCount == 1 ? "1 song" : "\(playlist.songCount) songs") · \(minutes) min")
                        HStack(spacing: 18) {
                            Button {
                                player.play(songs: songs, startingAt: 0)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                            }
                            .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                            .frame(width: 160)
                            .disabled(songs.isEmpty)

                            Button {
                                player.enqueue(songs: songs)
                            } label: {
                                Label("Add to queue", systemImage: "text.badge.plus")
                            }
                            .buttonStyle(LunePlainButtonStyle())
                            .disabled(songs.isEmpty)
                            .fixedSize()

                            Spacer()

                            Menu {
                                Button { sortOrder = nil } label: { sortMenuLabel("Playlist order", selected: sortOrder == nil) }
                                Divider()
                                ForEach(SongSortOrder.allCases, id: \.self) { order in
                                    Button { sortOrder = order } label: { sortMenuLabel(order.rawValue, selected: sortOrder == order) }
                                }
                            } label: {
                                LuneMenuLabel(title: "Sort: \(sortOrder?.rawValue ?? "Playlist order")")
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }
                    }
                }

                LazyVStack(spacing: 0) {
                    // Keyed by position: a playlist may contain the same song more than once.
                    ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                        SongRow(song: song, showAlbum: true, collection: songs, number: index + 1, position: index)
                    }
                }
            }
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(LuneColor.ground)
    }
}
