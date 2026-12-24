import SwiftUI

struct AlbumGridView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DrawerModel.self) private var drawer
    @State private var searchText = ""
    @State private var sortOrder = AlbumSortOrder.name
    @State private var genreFilter: String? = nil
    @State private var useGridView = true

    private var availableGenres: [String] {
        Array(Set(library.albums.compactMap(\.genre))).sorted()
    }

    private var displayedAlbums: [Album] {
        var result = library.albums

        if let genre = genreFilter {
            result = result.filter { $0.genre == genre }
        }
        if !searchText.isEmpty {
            result = result.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                $0.artist.localizedCaseInsensitiveContains(searchText)
            }
        }
        return AlbumSortOrder.sorted(result, by: sortOrder)
    }

    private var subtitle: String? {
        let count = library.albums.count
        if library.error != nil && count == 0 { return nil }
        if library.isLoading && count == 0 { return "Loading your library" }
        return count == 1 ? "1 album" : "\(count) albums"
    }

    var body: some View {
        let albums = displayedAlbums
        LibraryPage(title: "Albums", subtitle: subtitle) {
            HStack(spacing: 10) {
                LuneSearchField(prompt: "Search albums", text: $searchText)
                AlbumSortMenu(sortOrder: $sortOrder)
                genreMenu
                ViewModeToggle(useGrid: $useGridView)
            }
        } content: {
            if albums.isEmpty && library.isLoading {
                SkeletonTileGrid()
            } else if library.albums.isEmpty, let error = library.error {
                LibraryLoadErrorView(message: error)
            } else if albums.isEmpty {
                LibraryEmptyLine(text: searchText.isEmpty && genreFilter == nil
                                 ? "No albums on this server yet."
                                 : "No albums match. Try another search or genre.",
                                 systemImage: "square.stack", title: "No albums")
            } else if useGridView {
                LazyVGrid(columns: AlbumTile.columns, alignment: .leading, spacing: 28) {
                    ForEach(albums) { album in
                        AlbumTile(album: album) { drawer.open(.album(album)) }
                    }
                }
            } else {
                LazyVStack(spacing: 4) {
                    ForEach(albums) { album in
                        AlbumListRow(album: album) { drawer.open(.album(album)) }
                    }
                }
            }
        }
        .task { await library.loadLibrary() }
        #if DEBUG
        .onAppear { if SnapshotState.current == .albumList { useGridView = false } }
        #endif
    }

    private var genreMenu: some View {
        Menu {
            Button { genreFilter = nil } label: { sortMenuLabel("All genres", selected: genreFilter == nil) }
            Divider()
            ForEach(availableGenres, id: \.self) { genre in
                Button { genreFilter = genre } label: { sortMenuLabel(genre, selected: genreFilter == genre) }
            }
        } label: {
            LuneMenuLabel(title: genreFilter ?? "All genres")
        }
        .luneMenuControl()
        .accessibilityLabel("Genre filter: \(genreFilter ?? "All genres")")
    }
}

// MARK: - Page scaffold

/// A library collection page (1f.3, 1f.4): the top bar, the large title with one line of
/// context, a controls row, then the collection. A sidebar destination has no Back; its one
/// top-bar action, if any, sits at the right. Scrolling stops above the playback bar (the bar
/// is an inset), and the bar title fades in once the large title scrolls away.
struct LibraryPage<Controls: View, Content: View, BarAction: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content
    @ViewBuilder var barAction: BarAction
    @State private var titleHidden = false

    var body: some View {
        VStack(spacing: 0) {
            LuneTopBar(title: title, showsTitle: titleHidden) { barAction }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    LunePageHeader(title: title, subtitle: subtitle)
                        .luneTitleAnchor(isHidden: $titleHidden)
                    controls
                    content
                }
                .padding(.horizontal, LuneMetric.pagePadding)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .lunePageScrollSpace()
        }
        .background(LuneColor.ground)
        .navigationTitle(title)
    }
}

extension LibraryPage where BarAction == EmptyView {
    init(title: String, subtitle: String? = nil, @ViewBuilder controls: () -> Controls, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, controls: controls, content: content, barAction: { EmptyView() })
    }
}

struct LibraryEmptyLine: View {
    let text: String
    var systemImage: String? = nil
    var title: String = "Nothing here"

    var body: some View {
        LuneMessageView(title: title, message: text, systemImage: systemImage)
    }
}

/// Shown in place of an empty collection when the library failed to load, so an unreachable
/// server is never mistaken for an empty one.
struct LibraryLoadErrorView: View {
    let message: String
    @Environment(LibraryStore.self) private var library

    var body: some View {
        if library.needsSignIn {
            VStack(spacing: 0) {
                LuneMessageView(title: "Sign in to your server again", message: message,
                                systemImage: "key",
                                actionTitle: "Open Settings", actionIsPrimary: true) {
                    AppRouter.shared.selection = .settings
                }
                // Enough when the keychain was only locked.
                Button("Try again") { Task { await library.loadLibrary() } }
                    .buttonStyle(LunePlainButtonStyle())
                    .padding(.top, -28)
            }
        } else {
            LuneMessageView(title: "Couldn't load your library", message: message,
                            systemImage: "exclamationmark.triangle",
                            actionTitle: "Try again", actionIsPrimary: true) {
                Task { await library.loadLibrary() }
            }
        }
    }
}

extension View {
    /// A `Menu` that shows its `LuneMenuLabel` fill (a borderless menu style would flatten it).
    func luneMenuControl() -> some View {
        menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
    }
}

/// Grid or list, as the 1f.10 segmented control with two icon segments.
struct ViewModeToggle: View {
    @Binding var useGrid: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(systemImage: "square.grid.2x2", label: "Grid", isSelected: useGrid, grid: true)
            segment(systemImage: "list.bullet", label: "List", isSelected: !useGrid, grid: false)
        }
        .padding(4)
        .background(LuneColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func segment(systemImage: String, label: String, isSelected: Bool, grid: Bool) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { useGrid = grid } } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isSelected ? LuneColor.onPrimary : LuneColor.ink)
                .frame(width: 48, height: 44)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                            .fill(LuneColor.primaryFill)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(LuneBareButtonStyle(radius: LuneMetric.radiusControl))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    /// The page draws its own large title, so the toolbar doesn't repeat it.
    @ViewBuilder
    func hidesToolbarTitle() -> some View {
        if #available(macOS 15.0, *) {
            toolbar(removing: .title)
        } else {
            self
        }
    }
}

// MARK: - Album tile

/// No container: the artwork's edge is the tile, and the labels sit directly under it.
struct AlbumTile: View {
    static let columns = [GridItem(.adaptive(minimum: 160, maximum: 220), spacing: 24, alignment: .top)]

    let album: Album
    let open: () -> Void
    @Environment(PlayerEngine.self) private var player
    @State private var isHovered = false

    private var detail: String {
        [album.artist, album.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LuneMetric.imageToTitle) {
            ZStack(alignment: .bottomTrailing) {
                Button(action: open) {
                    AsyncArtwork(coverArtId: album.coverArtId, size: 400)
                        .aspectRatio(1, contentMode: .fit)
                }
                .buttonStyle(LuneBareButtonStyle())
                .drawerOpener(.album(album))
                .accessibilityLabel("\(album.name), \(detail)")
                .accessibilityHint("Opens the album")

                if isHovered {
                    Button {
                        Task {
                            let songs = (try? await SubsonicClient.shared.getAlbum(id: album.id))?.songs ?? album.songs
                            player.play(songs: songs, startingAt: 0)
                        }
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(LuneColor.onPrimary)
                            .frame(width: 38, height: 38)
                            .background(LuneColor.primaryFill, in: Circle())
                    }
                    .buttonStyle(LuneBareButtonStyle())
                    .padding(10)
                    .accessibilityLabel("Play \(album.name)")
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isHovered)

            VStack(alignment: .leading, spacing: 3) {
                Text(album.name)
                    .font(LuneFont.bodyStrong)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(2)
                Text(detail)
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.inkMuted)
                    .lineLimit(1)
            }
            .accessibilityHidden(true)
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Open Album", action: open)
        }
    }
}

/// One roomy row per album: name and one line of detail.
struct AlbumListRow: View {
    let album: Album
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            LuneRowContent(
                name: album.name,
                detail: [album.artist, album.year.map(String.init), album.genre].compactMap { $0 }.joined(separator: " · ")
            ) {
                AsyncArtwork(coverArtId: album.coverArtId, size: 120, cornerRadius: 12)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(RowButtonStyle())
        .drawerOpener(.album(album))
    }
}
