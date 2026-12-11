import SwiftUI

enum ArtistSortOrder: String, CaseIterable {
    case name = "Name"
    case albumCount = "Album Count"
}

struct ArtistListView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @State private var searchText = ""
    @State private var sortOrder = ArtistSortOrder.name
    @State private var useGridView = false

    private let columns = [GridItem(.adaptive(minimum: 140, maximum: 180), spacing: 24, alignment: .top)]

    private var filtered: [Artist] {
        var result = library.artists
        if !searchText.isEmpty {
            result = result.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        switch sortOrder {
        case .name:       return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .albumCount: return result.sorted { $0.albumCount > $1.albumCount }
        }
    }

    private var subtitle: String {
        library.artists.count == 1 ? "1 artist" : "\(library.artists.count) artists"
    }

    var body: some View {
        let artists = filtered
        LibraryPage(title: "Artists", subtitle: subtitle) {
            HStack(spacing: 10) {
                LuneSearchField(prompt: "Search artists", text: $searchText)
                Menu {
                    ForEach(ArtistSortOrder.allCases, id: \.self) { order in
                        Button { sortOrder = order } label: { sortMenuLabel(order.rawValue, selected: sortOrder == order) }
                    }
                } label: {
                    LuneMenuLabel(title: "Sort: \(sortOrder.rawValue)")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                ViewModeToggle(useGrid: $useGridView)
            }
        } content: {
            if artists.isEmpty && library.isLoading {
                SkeletonRows(count: 8)
            } else if artists.isEmpty {
                LibraryEmptyLine(text: searchText.isEmpty ? "No artists on this server yet." : "No artists match that search.")
            } else if useGridView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 28) {
                    ForEach(artists) { artist in
                        Button { drawer.open(.artist(artist)) } label: {
                            VStack(alignment: .leading, spacing: LuneMetric.imageToTitle) {
                                AsyncArtwork(coverArtId: artist.coverArtId, size: 300, cornerRadius: 999)
                                    .aspectRatio(1, contentMode: .fit)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(artist.name).font(LuneFont.bodyStrong).lineLimit(2)
                                    Text(albumCount(artist)).font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(LuneBareButtonStyle())
                        .drawerOpener(.artist(artist))
                        .accessibilityLabel("\(artist.name), \(albumCount(artist))")
                    }
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(artists) { artist in
                        Button { drawer.open(.artist(artist)) } label: {
                            HStack(spacing: 14) {
                                AsyncArtwork(coverArtId: artist.coverArtId, size: 120, cornerRadius: 999)
                                    .frame(width: 44, height: 44)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(artist.name).font(LuneFont.bodyStrong).lineLimit(1)
                                    Text(albumCount(artist)).font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted)
                                }
                                Spacer(minLength: 12)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(LuneColor.inkMuted)
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RowButtonStyle())
                        .drawerOpener(.artist(artist))
                    }
                }
            }
        }
    }

    private func albumCount(_ artist: Artist) -> String {
        artist.albumCount == 1 ? "1 album" : "\(artist.albumCount) albums"
    }
}

/// An artist's albums, shown in the detail drawer.
struct ArtistDetailView: View {
    let artist: Artist
    @Environment(DrawerModel.self) private var drawer
    @State private var loadedArtist: Artist?
    @State private var sortOrder = AlbumSortOrder.year

    private var displayArtist: Artist { loadedArtist ?? artist }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                HStack(alignment: .center, spacing: 20) {
                    AsyncArtwork(coverArtId: displayArtist.coverArtId, size: 300, cornerRadius: 999)
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                    LunePageHeader(title: displayArtist.name,
                                   subtitle: displayArtist.albumCount == 1 ? "1 album" : "\(displayArtist.albumCount) albums")
                }

                HStack {
                    AlbumSortMenu(sortOrder: $sortOrder)
                    Spacer()
                }

                LazyVGrid(columns: AlbumTile.columns, alignment: .leading, spacing: 28) {
                    ForEach(AlbumSortOrder.sorted(displayArtist.albums, by: sortOrder)) { album in
                        AlbumTile(album: album) { drawer.push(.album(album)) }
                    }
                }
            }
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.bottom, 24)
        }
        .task { loadedArtist = try? await SubsonicClient.shared.getArtist(id: artist.id) }
    }
}
