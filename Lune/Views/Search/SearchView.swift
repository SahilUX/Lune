import SwiftUI

/// Server-wide search across artists, albums and songs, from the sidebar or Edit > Find
/// (Cmd-F). Results open in the detail drawer.
struct SearchView: View {
    /// Bumped by Find to move keyboard focus into the field.
    var focusRequest = 0
    @Environment(DrawerModel.self) private var drawer
    @State private var query = ""
    @State private var result: SearchResult?
    @State private var isSearching = false
    @State private var searchError: String?
    /// Bumped by Try again to repeat the same search.
    @State private var attempt = 0

    private struct SearchKey: Hashable {
        let query: String
        let attempt: Int
    }

    var body: some View {
        LibraryPage(title: "Search", subtitle: "Artists, albums and songs on your server") {
            LuneSearchField(prompt: "Search your library", text: $query, focusRequest: focusRequest)
        } content: {
            if query.isEmpty {
                LibraryEmptyLine(text: "Type to search artists, albums and songs.",
                                 systemImage: "magnifyingglass", title: "Search your library")
            } else if isSearching {
                SkeletonRows(count: 6)
            } else if let searchError {
                LuneMessageView(title: "Couldn't search", message: searchError,
                                systemImage: "exclamationmark.triangle",
                                actionTitle: "Try again", actionIsPrimary: true) { attempt += 1 }
            } else if let result, !(result.artists.isEmpty && result.albums.isEmpty && result.songs.isEmpty) {
                VStack(alignment: .leading, spacing: LuneMetric.groupSpacing) {
                    if !result.artists.isEmpty {
                        section("Artists") {
                            ForEach(result.artists) { artist in
                                Button { drawer.open(.artist(artist)) } label: {
                                    LuneRowContent(name: artist.name,
                                                   detail: artist.albumCount == 1 ? "1 album" : "\(artist.albumCount) albums") {
                                        AsyncArtwork(coverArtId: artist.coverArtId, size: 120, cornerRadius: 999)
                                            .frame(width: 40, height: 40)
                                            .clipShape(Circle())
                                            .accessibilityHidden(true)
                                    }
                                }
                                .buttonStyle(RowButtonStyle())
                                .drawerOpener(.artist(artist))
                            }
                        }
                    }
                    if !result.albums.isEmpty {
                        section("Albums") {
                            ForEach(result.albums) { album in
                                AlbumListRow(album: album) { drawer.open(.album(album)) }
                            }
                        }
                    }
                    if !result.songs.isEmpty {
                        section("Songs") {
                            ForEach(result.songs) { song in
                                SongRow(song: song, showAlbum: true)
                            }
                        }
                    }
                }
            } else {
                LibraryEmptyLine(text: "Nothing matches “\(query)”. Try another spelling or a shorter search.",
                                 systemImage: "magnifyingglass", title: "No results")
            }
        }
        // A new keystroke cancels the previous task, so a slow earlier search can never
        // overwrite a later one (or repopulate results after the field was cleared).
        #if DEBUG
        .onAppear { if let fixture = SnapshotState.current?.searchQuery { query = fixture } }
        #endif
        .task(id: SearchKey(query: query, attempt: attempt)) {
            guard !query.isEmpty else { result = nil; searchError = nil; isSearching = false; return }
            #if DEBUG
            if SnapshotState.current == .searchError { searchError = "Could not connect to the server."; return }
            if SnapshotState.current != nil { result = SnapshotFixtures.search(query); return }
            #endif
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            isSearching = true
            do {
                let found = try await SubsonicClient.shared.search(query: query)
                guard !Task.isCancelled else { return }
                result = found
                searchError = nil
            } catch {
                guard !Task.isCancelled else { return }
                result = nil
                searchError = error.localizedDescription
            }
            isSearching = false
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LuneSectionHeading(title)
            VStack(spacing: 4) { content() }
        }
    }
}
