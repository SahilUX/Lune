import SwiftUI

// MARK: - Genres

struct GenreListView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @State private var sortByCount = false
    @State private var useGridView = true

    private struct GenreSummary {
        let name: String
        let songCount: Int
        let albums: [Album]
    }

    private var genres: [GenreSummary] {
        var map: [String: [Album]] = [:]
        for album in library.albums {
            if let g = album.genre { map[g, default: []].append(album) }
        }
        let summaries = map.map { GenreSummary(name: $0.key, songCount: $0.value.reduce(0) { $0 + $1.songCount }, albums: $0.value) }
        return sortByCount
            ? summaries.sorted { $0.songCount > $1.songCount }
            : summaries.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 24, alignment: .top)]

    private func subtitle(count: Int) -> String? {
        if library.error != nil && library.albums.isEmpty { return nil }
        return count == 1 ? "1 genre" : "\(count) genres"
    }

    var body: some View {
        let genres = genres
        LibraryPage(title: "Genres", subtitle: subtitle(count: genres.count)) {
            HStack(spacing: 10) {
                Menu {
                    Button { sortByCount = false } label: { sortMenuLabel("Name", selected: !sortByCount) }
                    Button { sortByCount = true } label: { sortMenuLabel("Song Count", selected: sortByCount) }
                } label: {
                    LuneMenuLabel(title: "Sort: \(sortByCount ? "Song Count" : "Name")")
                }
                .luneMenuControl()
                Spacer()
                ViewModeToggle(useGrid: $useGridView)
            }
        } content: {
            if genres.isEmpty && library.isLoading {
                SkeletonTileGrid()
            } else if library.albums.isEmpty, let error = library.error {
                LibraryLoadErrorView(message: error)
            } else if genres.isEmpty {
                LibraryEmptyLine(text: "No genres yet. Genres come from your albums' tags.",
                                 systemImage: "guitars", title: "No genres")
            } else if useGridView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 28) {
                    ForEach(genres, id: \.name) { genre in
                        Button { drawer.open(.genre(genre.name)) } label: {
                            VStack(alignment: .leading, spacing: LuneMetric.imageToTitle) {
                                GenreArtwork(albums: genre.albums)
                                    .aspectRatio(1, contentMode: .fit)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(genre.name).font(LuneFont.bodyStrong).foregroundStyle(LuneColor.ink).lineLimit(2)
                                    Text(summary(genre)).font(LuneFont.detail).foregroundStyle(LuneColor.inkMuted)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(LuneBareButtonStyle())
                        .drawerOpener(.genre(genre.name))
                        .accessibilityLabel("\(genre.name), \(summary(genre))")
                    }
                }
            } else {
                LazyVStack(spacing: 4) {
                    ForEach(genres, id: \.name) { genre in
                        Button { drawer.open(.genre(genre.name)) } label: {
                            LuneRowContent(name: genre.name, detail: summary(genre)) {
                                GenreArtwork(albums: genre.albums)
                                    .frame(width: 40, height: 40)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(RowButtonStyle())
                        .drawerOpener(.genre(genre.name))
                    }
                }
            }
        }
    }

    private func summary(_ genre: GenreSummary) -> String {
        let songs = genre.songCount == 1 ? "1 song" : "\(genre.songCount) songs"
        let albums = genre.albums.count == 1 ? "1 album" : "\(genre.albums.count) albums"
        return "\(songs) · \(albums)"
    }
}

/// A genre's tile is made of its albums' covers: the artwork edge is the tile.
struct GenreArtwork: View {
    let albums: [Album]

    var body: some View {
        CoverMosaic(coverArtIds: albums.map(\.coverArtId))
    }
}

/// A genre's albums, shown in the detail drawer.
struct GenreDetailView: View {
    let genre: String
    let albums: [Album]
    @Environment(DrawerModel.self) private var drawer
    @State private var sortOrder = AlbumSortOrder.name

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                LunePageHeader(title: genre, subtitle: albums.count == 1 ? "1 album" : "\(albums.count) albums")
                VStack(alignment: .leading, spacing: 16) {
                    LuneSectionHeading("Albums")
                    HStack {
                        AlbumSortMenu(sortOrder: $sortOrder)
                        Spacer()
                    }
                }
                LazyVGrid(columns: AlbumTile.columns, alignment: .leading, spacing: 28) {
                    ForEach(AlbumSortOrder.sorted(albums, by: sortOrder)) { album in
                        AlbumTile(album: album) { drawer.push(.album(album)) }
                    }
                }
            }
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Favorites

struct FavoritesView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @State private var sortOrder = SongSortOrder.title
    @State private var searchText = ""

    private var songs: [Song] {
        let filtered = searchText.isEmpty ? library.starredSongs :
            library.starredSongs.filter {
                $0.title.localizedCaseInsensitiveContains(searchText) ||
                $0.artist.localizedCaseInsensitiveContains(searchText)
            }
        return SongSortOrder.sorted(filtered, by: sortOrder)
    }

    var body: some View {
        let songs = songs
        Group {
            if library.starredSongs.isEmpty && !library.isLoading {
                LibraryPage(title: "Favorites") {
                    EmptyView()
                } content: {
                    if let error = library.error {
                        LibraryLoadErrorView(message: error)
                    } else {
                        LuneMessageView(
                            title: "No favorites yet",
                            message: "Heart a song in the player or from its menu, and it shows up here, ready to shuffle.",
                            systemImage: "heart")
                    }
                }
            } else {
                LibraryPage(title: "Favorites",
                            subtitle: library.starredSongs.count == 1 ? "1 song" : "\(library.starredSongs.count) songs") {
                    HStack(spacing: 10) {
                        LuneSearchField(prompt: "Search favorites", text: $searchText)
                        SongSortMenu(sortOrder: $sortOrder)
                        Button {
                            var shuffled = songs
                            shuffled.shuffle()
                            player.play(songs: shuffled, startingAt: 0)
                        } label: { Label("Shuffle", systemImage: "shuffle") }
                        .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                        .fixedSize()
                        .disabled(songs.isEmpty)
                    }
                } content: {
                    if library.starredSongs.isEmpty {
                        SkeletonRows(count: 8)
                    } else if songs.isEmpty {
                        LibraryEmptyLine(text: "No favorites match that search.",
                                 systemImage: "heart", title: "No favorites")
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(songs) { song in
                                SongRow(song: song, showAlbum: true)
                            }
                        }
                    }
                }
            }
        }
        .task { await library.refreshStarred() }
    }
}

// MARK: - Shared sort enums + menus

enum AlbumSortOrder: String, CaseIterable {
    case name = "Name"
    case artist = "Artist"
    case year = "Year"

    static func sorted(_ albums: [Album], by order: AlbumSortOrder) -> [Album] {
        switch order {
        case .name:   return albums.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .artist: return albums.sorted { $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending }
        case .year:   return albums.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        }
    }
}

enum SongSortOrder: String, CaseIterable {
    case title = "Title"
    case artist = "Artist"
    case album = "Album"
    case duration = "Duration"

    static func sorted(_ songs: [Song], by order: SongSortOrder) -> [Song] {
        switch order {
        case .title:    return songs.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:   return songs.sorted { $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending }
        case .album:    return songs.sorted { $0.album.localizedCaseInsensitiveCompare($1.album) == .orderedAscending }
        case .duration: return songs.sorted { $0.duration < $1.duration }
        }
    }
}

struct AlbumSortMenu: View {
    @Binding var sortOrder: AlbumSortOrder
    var body: some View {
        Menu {
            ForEach(AlbumSortOrder.allCases, id: \.self) { order in
                Button { sortOrder = order } label: {
                    sortMenuLabel(order.rawValue, selected: sortOrder == order)
                }
            }
        } label: {
            LuneMenuLabel(title: "Sort: \(sortOrder.rawValue)")
        }
        .luneMenuControl()
        .accessibilityLabel("Sort by \(sortOrder.rawValue)")
    }
}

struct SongSortMenu: View {
    @Binding var sortOrder: SongSortOrder
    var body: some View {
        Menu {
            ForEach(SongSortOrder.allCases, id: \.self) { order in
                Button { sortOrder = order } label: {
                    sortMenuLabel(order.rawValue, selected: sortOrder == order)
                }
            }
        } label: {
            LuneMenuLabel(title: "Sort: \(sortOrder.rawValue)")
        }
        .luneMenuControl()
        .accessibilityLabel("Sort by \(sortOrder.rawValue)")
    }
}

@ViewBuilder
func sortMenuLabel(_ title: String, selected: Bool) -> some View {
    if selected {
        Label(title, systemImage: "checkmark")
    } else {
        Text(title)
    }
}
