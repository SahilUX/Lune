import SwiftUI

/// An album, shown in the detail drawer: the cover is the hero, Play is the one filled action.
struct AlbumDetailView: View {
    let album: Album
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @State private var loadedAlbum: Album?
    @State private var loadError: String?
    @State private var attempt = 0

    private var displayAlbum: Album { loadedAlbum ?? album }
    /// Disc/track order. Display, Play and Add to Queue all use this, so they agree.
    private var sortedSongs: [Song] { displayAlbum.songs.sorted(by: trackOrder) }

    private var facts: String {
        let songs = displayAlbum.songs.isEmpty ? displayAlbum.songCount : displayAlbum.songs.count
        let minutes = max(1, displayAlbum.duration / 60)
        return [displayAlbum.artist,
                displayAlbum.year.map(String.init),
                songs == 1 ? "1 song" : "\(songs) songs",
                "\(minutes) min"].compactMap { $0 }.joined(separator: " · ")
    }

    private var artist: Artist? {
        library.artists.first { $0.id == displayAlbum.artistId }
            ?? library.artists.first { $0.name == displayAlbum.artist }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                HStack(alignment: .bottom, spacing: 24) {
                    AsyncArtwork(coverArtId: displayAlbum.coverArtId, size: 600, cornerRadius: 22)
                        .frame(width: 200, height: 200)
                        .accessibilityHidden(true)
                    LunePageHeader(title: displayAlbum.name, subtitle: facts)
                }

                // One filled action, then plain text actions (1e.3), on their own line so
                // none of them is squeezed.
                HStack(spacing: 20) {
                    Button {
                        player.play(songs: sortedSongs, startingAt: 0)
                    } label: {
                        Label("Play", systemImage: "play.fill")
                    }
                    .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                    .fixedSize()
                    .disabled(sortedSongs.isEmpty)

                    Button {
                        player.enqueue(songs: sortedSongs)
                    } label: {
                        Label("Add to queue", systemImage: "text.badge.plus")
                    }
                    .buttonStyle(LunePlainButtonStyle())
                    .fixedSize()
                    .disabled(sortedSongs.isEmpty)

                    if let artist {
                        Button("More by this artist") { drawer.push(.artist(artist)) }
                            .buttonStyle(LunePlainButtonStyle(muted: true))
                            .fixedSize()
                            .accessibilityHint("Shows the artist's albums")
                    }
                    Spacer(minLength: 0)
                }

                if let loadError, sortedSongs.isEmpty {
                    LuneErrorBox(title: "Couldn't load this album", message: loadError) { attempt += 1 }
                }

                LazyVStack(spacing: 4) {
                    ForEach(sortedSongs) { song in
                        SongRow(song: song, showAlbum: false, collection: sortedSongs)
                    }
                }
            }
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.bottom, 24)
        }
        .task(id: attempt) {
            do {
                loadedAlbum = try await SubsonicClient.shared.getAlbum(id: album.id)
                loadError = nil
            } catch {
                if !Task.isCancelled { loadError = error.localizedDescription }
            }
        }
    }

    private func trackOrder(_ a: Song, _ b: Song) -> Bool {
        let discA = a.discNumber ?? 1
        let discB = b.discNumber ?? 1
        if discA != discB { return discA < discB }
        return (a.trackNumber ?? 0) < (b.trackNumber ?? 0)
    }
}
