import SwiftUI

enum SidebarItem: Hashable {
    case search, artists, albums, songs, genres, favorites, lastFMStats
    case playlist(String)
    case settings, about
}

/// 1f.2, Lune's sidebar: a 260 wide `surface` column drawn from the tokens, not the system's
/// split-view sidebar. The app tile and name at the top (below the window buttons), the
/// destinations as 44 tall rows, the playlists under their heading, and Settings and About at
/// the bottom. The selected row is the accent with `on-accent` content. Command-1 to Command-7
/// go to the destinations. The column is one stop in the Tab loop, like a Mac sidebar list: while
/// it has focus the up and down arrows move the selection through every row, playlists
/// included, and the selected row shows the focus ring.
struct SidebarView: View {
    static let width: CGFloat = 260

    @Binding var selection: SidebarItem?
    @Environment(LibraryStore.self) private var library
    @FocusState private var isFocused: Bool

    /// Every row in order, for the arrow keys.
    private var orderedItems: [SidebarItem] {
        Self.destinations.map(\.item) + library.playlists.map { .playlist($0.id) } + [.settings, .about]
    }

    /// The ring is for keyboard use only (1f.0): a click focuses the column without it.
    @State private var usingKeyboard = false

    /// A row was activated. Only a click moves focus into the column; Command-1 to Command-7
    /// leave focus where it is.
    private func focusFromClick() {
        guard let type = NSApp.currentEvent?.type, type == .leftMouseUp || type == .leftMouseDown else { return }
        usingKeyboard = false
        isFocused = true
    }

    private func move(_ direction: MoveCommandDirection) {
        usingKeyboard = true
        let items = orderedItems
        guard !items.isEmpty else { return }
        let current = selection.flatMap { items.firstIndex(of: $0) }
        switch direction {
        case .up: selection = items[max(0, (current ?? 1) - 1)]
        case .down: selection = items[min(items.count - 1, (current ?? -1) + 1)]
        default: break
        }
    }

    private static let destinations: [(title: String, icon: String, item: SidebarItem, key: KeyEquivalent)] = [
        ("Search", "magnifyingglass", .search, "1"),
        ("Artists", "music.mic", .artists, "2"),
        ("Albums", "square.stack", .albums, "3"),
        ("Songs", "music.note", .songs, "4"),
        ("Genres", "guitars", .genres, "5"),
        ("Favorites", "heart", .favorites, "6"),
        ("Last.fm", "chart.bar", .lastFMStats, "7"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, 44)   // the window's traffic-light buttons sit above
                .padding(.horizontal, 16)
                .padding(.bottom, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Self.destinations, id: \.title) { destination in
                        SidebarRow(title: destination.title, systemImage: destination.icon,
                                   isSelected: selection == destination.item, showsFocus: isFocused && usingKeyboard) {
                            focusFromClick()
                            selection = destination.item
                        }
                        .keyboardShortcut(destination.key, modifiers: .command)
                    }

                    if !library.playlists.isEmpty {
                        LuneSectionHeading("Playlists")
                            .padding(.horizontal, 12)
                            .padding(.top, 22)
                            .padding(.bottom, 6)
                        ForEach(library.playlists) { playlist in
                            SidebarRow(title: playlist.name, systemImage: "music.note.list",
                                       isSelected: selection == .playlist(playlist.id), showsFocus: isFocused && usingKeyboard) {
                                focusFromClick()
                                selection = .playlist(playlist.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)

            VStack(alignment: .leading, spacing: 2) {
                SidebarRow(title: "Settings", systemImage: "gearshape", isSelected: selection == .settings, showsFocus: isFocused && usingKeyboard) {
                    focusFromClick()
                    selection = .settings
                }
                SidebarRow(title: "About Lune", systemImage: "info.circle", isSelected: selection == .about, showsFocus: isFocused && usingKeyboard) {
                    focusFromClick()
                    selection = .about
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(LuneColor.surface)
        .background(WindowDragArea())
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        // Tabbing in is keyboard use too.
        .onChange(of: isFocused) { _, focused in
            // Best effort: a Tab shows the ring at once; otherwise the first arrow key does.
            usingKeyboard = focused && NSApp.currentEvent?.type == .keyDown
        }
        .onMoveCommand(perform: move)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sidebar")
    }

    /// The app tile at 28 and the name in Name style.
    private var header: some View {
        HStack(spacing: 10) {
            LuneAppIconTile(size: 28)
            Text("Lune")
                .font(LuneFont.name)
                .foregroundStyle(LuneColor.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A sidebar row: 44 tall, radius 10, 12 inner padding, a 20 icon and the label in Action style.
/// Default: icon `muted`, label `ink`. Selected: `accent` fill, `on-accent` icon and label.
/// Pressed: `ground` fill.
private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    /// The sidebar has keyboard focus: the selected row carries the ring.
    var showsFocus = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? LuneColor.onAccent : LuneColor.inkMuted)
                Text(title)
                    .font(LuneFont.action)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(isSelected ? LuneColor.onAccent : LuneColor.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowStyle(isSelected: isSelected))
        .overlay { LuneFocusRing(radius: LuneMetric.radiusControl, isFocused: showsFocus && isSelected) }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

private struct SidebarRowStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                    .fill(isSelected ? LuneColor.accent
                          : (configuration.isPressed || isHovered ? LuneColor.ground : .clear))
            )
            .luneButtonFocus(radius: LuneMetric.radiusControl)
            .onHover { isHovered = $0 }
    }
}
