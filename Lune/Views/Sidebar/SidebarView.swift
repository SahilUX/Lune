import SwiftUI

enum SidebarItem: Hashable {
    case search, artists, albums, songs, genres, favorites, lastFMStats
    case playlist(String)
}

/// The native split-view sidebar: a `List(selection:)`, so arrow keys, type-select, VoiceOver
/// selection and focus all behave as in any Mac sidebar. The selected row draws Lune's selected
/// navigation over the system highlight, which ignores the tint: an ink fill (black in light,
/// white in dark) with ground-coloured text, the same whether or not the window is active.
struct SidebarView: View {
    @Binding var selection: SidebarItem?
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        List(selection: $selection) {
            Section {
                row("Search", "magnifyingglass", .search)
                row("Artists", "music.mic", .artists)
                row("Albums", "square.stack", .albums)
                row("Songs", "music.note", .songs)
                row("Genres", "guitars", .genres)
                row("Favorites", "heart", .favorites)
                row("Last.fm", "chart.bar", .lastFMStats)
            } header: {
                header
            }

            if !library.playlists.isEmpty {
                // Playlists follow after a gap; no label above them.
                Section {
                    ForEach(library.playlists) { playlist in
                        row(playlist.name, "music.note.list", .playlist(playlist.id))
                    }
                } header: {
                    Spacer().frame(height: 6).accessibilityHidden(true)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .navigationTitle("Lune")
        .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 280)
    }

    /// The brand mark and Shuffle all, above the navigation rows. Shuffle all is an action,
    /// not a place, so it is a button and never selected.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                Text("Lune")
                    .font(LuneFont.heading)
                    .foregroundStyle(LuneColor.ink)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Button {
                var shuffled = library.songs
                shuffled.shuffle()
                player.play(songs: shuffled, startingAt: 0)
            } label: {
                Label {
                    Text("Shuffle all").font(LuneFont.body)
                } icon: {
                    Image(systemName: "shuffle").frame(width: 18)
                }
                .foregroundStyle(LuneColor.ink)
                .padding(.vertical, 4)
            }
            .buttonStyle(LunePlainButtonStyle())
            .disabled(library.songs.isEmpty)
        }
        .textCase(nil)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private func row(_ title: String, _ systemImage: String, _ item: SidebarItem) -> some View {
        SidebarRowLabel(title: title, systemImage: systemImage, isSelected: selection == item)
            .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
            .tag(item)
    }
}

private struct SidebarRowLabel: View {
    let title: String
    let systemImage: String
    let isSelected: Bool

    var body: some View {
        Label {
            Text(title).lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(isSelected ? LuneColor.onSelected : LuneColor.inkMuted)
        }
        .font(isSelected ? LuneFont.bodyStrong : LuneFont.body)
        .foregroundStyle(isSelected ? LuneColor.onSelected : LuneColor.ink)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        // Slightly larger than the label so it covers the system highlight underneath.
        .background {
            RoundedRectangle(cornerRadius: LuneMetric.radiusControl + 2, style: .continuous)
                .fill(isSelected ? LuneColor.selectedFill : .clear)
                .padding(.horizontal, -5)
                .padding(.vertical, -3)
        }
    }
}
