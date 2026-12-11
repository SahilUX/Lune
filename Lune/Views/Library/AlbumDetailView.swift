import SwiftUI

/// An album, shown in the detail drawer: the cover is the hero, Play is the one filled action.
struct AlbumDetailView: View {
    let album: Album
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @State private var loadedAlbum: Album?

    private var displayAlbum: Album { loadedAlbum ?? album }
    /// Disc/track order. Display, Play and Add to Queue all use this, so they agree.
    private var sortedSongs: [Song] { displayAlbum.songs.sorted(by: trackOrder) }

    private var facts: String {
        let songs = displayAlbum.songs.isEmpty ? displayAlbum.songCount : displayAlbum.songs.count
        let minutes = max(1, displayAlbum.duration / 60)
        return [displayAlbum.year.map(String.init),
                songs == 1 ? "1 track" : "\(songs) tracks",
                "\(minutes) min",
                displayAlbum.genre].compactMap { $0 }.joined(separator: " · ")
    }

    private var artist: Artist? {
        library.artists.first { $0.id == displayAlbum.artistId }
            ?? library.artists.first { $0.name == displayAlbum.artist }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                LunePageHeader(title: displayAlbum.name)

                HStack(alignment: .top, spacing: 28) {
                    AsyncArtwork(coverArtId: displayAlbum.coverArtId, size: 600)
                        .frame(width: 220, height: 220)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 10) {
                        if let artist {
                            Button(displayAlbum.artist) { drawer.push(.artist(artist)) }
                                .buttonStyle(LunePlainButtonStyle())
                                .font(LuneFont.title)
                                .accessibilityHint("Shows the artist's albums")
                        } else {
                            Text(displayAlbum.artist).font(LuneFont.title)
                        }
                        Text(facts)
                            .font(LuneFont.body)
                            .foregroundStyle(LuneColor.inkMuted)

                        Button {
                            player.play(songs: sortedSongs, startingAt: 0)
                        } label: {
                            Label("Play", systemImage: "play.fill")
                        }
                        .buttonStyle(LunePrimaryButtonStyle())
                        .disabled(sortedSongs.isEmpty)
                        .padding(.top, 10)

                        Button {
                            player.enqueue(songs: sortedSongs)
                        } label: {
                            Label("Add to queue", systemImage: "text.badge.plus")
                        }
                        .buttonStyle(LunePlainButtonStyle())
                        .disabled(sortedSongs.isEmpty)
                    }
                    .frame(maxWidth: 320, alignment: .leading)
                }

                VStack(spacing: 0) {
                    ForEach(sortedSongs) { song in
                        SongRow(song: song, showAlbum: false, collection: sortedSongs)
                    }
                }

                HStack {
                    Spacer()
                    Button("Done") { drawer.close() }
                        .buttonStyle(LunePlainButtonStyle())
                        .accessibilityHint("Closes the album and returns to the collection")
                }
            }
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.bottom, 24)
        }
        .task {
            if let loaded = try? await SubsonicClient.shared.getAlbum(id: album.id) {
                loadedAlbum = loaded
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
