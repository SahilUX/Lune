import SwiftUI

/// What a detail drawer shows. Album, artist, genre and playlist details open in a drawer over
/// the collection instead of replacing it; a selection inside the drawer pushes onto the
/// drawer's stack, and Back returns one step.
enum DrawerRoute: Hashable {
    case album(Album)
    case artist(Artist)
    case genre(String)
    /// A sidebar playlist, by id. It opens over the collection that was on screen.
    case playlist(String)
}

@MainActor
@Observable
final class DrawerModel {
    private(set) var stack: [DrawerRoute] = []
    /// The route the drawer was last opened with from the collection, kept after it closes so
    /// keyboard focus can go back to the tile or row that opened it.
    private(set) var lastOpened: DrawerRoute?

    var isOpen: Bool { !stack.isEmpty }
    var top: DrawerRoute? { stack.last }
    var root: DrawerRoute? { stack.first }
    var canGoBack: Bool { stack.count > 1 }

    /// Opens a drawer from the collection, replacing whatever it showed.
    func open(_ route: DrawerRoute) {
        stack = [route]
        lastOpened = route
    }

    /// Shows a route inside the open drawer, so Back returns to the current one.
    func push(_ route: DrawerRoute) {
        guard isOpen else { return open(route) }
        guard route != top else { return }
        stack.append(route)
    }

    func back() {
        if stack.count > 1 { stack.removeLast() } else { stack.removeAll() }
    }

    func close() { stack.removeAll() }

    /// Opens from the collection, or pushes when already inside the drawer.
    func show(_ route: DrawerRoute, fromDrawer: Bool) {
        fromDrawer ? push(route) : open(route)
    }
}

private struct InDrawerKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DrawerCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True for views inside the detail drawer.
    var isInDrawer: Bool {
        get { self[InDrawerKey.self] }
        set { self[InDrawerKey.self] = newValue }
    }

    /// True while a player overlay covers the drawer: the drawer then gives up Escape and
    /// keyboard focus, so Escape closes the player and not the hidden drawer.
    var isDrawerCovered: Bool {
        get { self[DrawerCoveredKey.self] }
        set { self[DrawerCoveredKey.self] = newValue }
    }
}

/// Presents the detail drawer over the content it modifies. While it is open the drawer is
/// modal for that content: the collection behind it leaves the keyboard focus loop and the
/// accessibility tree, and focus moves into the drawer. Closing it returns focus to the tile
/// or row that opened it (see `drawerOpener`).
struct DetailDrawerHost: ViewModifier {
    @Environment(DrawerModel.self) private var drawer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .disabled(drawer.isOpen)
            .accessibilityHidden(drawer.isOpen)
            .overlay {
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        if drawer.isOpen {
                            LuneColor.scrim
                                .contentShape(Rectangle())
                                .onTapGesture { drawer.close() }
                                .accessibilityHidden(true)
                                .transition(.opacity)

                            DetailDrawerPanel()
                                .frame(width: min(max(geo.size.width * 0.72, 560), 860, geo.size.width))
                                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .trailing)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.32), value: drawer.stack)
    }
}

private struct DetailDrawerPanel: View {
    @Environment(DrawerModel.self) private var drawer
    @Environment(LibraryStore.self) private var library
    @Environment(\.isDrawerCovered) private var isCovered
    @FocusState private var backFocused: Bool

    /// 1f.11: the drawer's left corners are rounded 28.
    private static let shape = UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28,
                                                      bottomTrailingRadius: 0, topTrailingRadius: 0,
                                                      style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The 1f.3 bar, built inline on `raised`: Back carries Escape and the keyboard focus,
            // and an invisible button carries Command-[ (a button takes only one shortcut).
            HStack {
                Button {
                    drawer.back()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 20)
                        Text("Back").font(LuneFont.action)
                    }
                    .foregroundStyle(LuneColor.ink)
                    .padding(.leading, 10)
                    .padding(.trailing, 14)
                    .frame(height: 44)
                    .background(LuneColor.fill, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(DrawerBackStyle())
                // Escape belongs to a player overlay while one is showing.
                .keyboardShortcut(isCovered ? nil : .cancelAction)
                .focused($backFocused)
                #if DEBUG
                // The screenshot harness can't give its window keyboard focus; this draws the ring.
                .environment(\.showsFocusSpecimen, SnapshotState.current == .focus)
                #endif
                .accessibilityLabel(drawer.canGoBack ? "Back" : "Back to the collection")
                .background {
                    Button("Back") { drawer.back() }
                        .keyboardShortcut("[", modifiers: .command)
                        .frame(width: 0, height: 0)
                        .opacity(0)
                        .accessibilityHidden(true)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 56)

            Group {
                switch drawer.top {
                case .album(let album): AlbumDetailView(album: album)
                case .artist(let artist): ArtistDetailView(artist: artist)
                case .genre(let genre): GenreDetailView(genre: genre, albums: library.albums.filter { $0.genre == genre })
                case .playlist(let id): PlaylistDetailView(playlistId: id)
                case nil: EmptyView()
                }
            }
            .id(drawer.top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .environment(\.isInDrawer, true)
        .background(LuneColor.raised, in: Self.shape)
        .clipShape(Self.shape)
        .disabled(isCovered)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        // Focus moves into the drawer when it opens and when its contents change, since the
        // control that had focus has just been replaced.
        .onAppear { focusBack() }
        .onChange(of: drawer.top) { _, _ in focusBack() }
        .onChange(of: isCovered) { _, covered in if !covered { focusBack() } }
    }

    private func focusBack() {
        DispatchQueue.main.async { backFocused = true }
    }
}

private struct DrawerBackStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .luneButtonFocus(radius: 22)
    }
}

/// Marks a control that opens `route` in the drawer from the collection. When that drawer
/// closes, keyboard focus returns here. (The control's button style draws the focus ring.)
private struct DrawerOpener: ViewModifier {
    let route: DrawerRoute?
    @Environment(DrawerModel.self) private var drawer
    @Environment(\.isInDrawer) private var isInDrawer
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .onChange(of: drawer.isOpen) { _, open in
                // Wait a turn: the collection is re-enabled in the same update.
                guard !open, !isInDrawer, let route, drawer.lastOpened == route else { return }
                DispatchQueue.main.async { isFocused = true }
            }
    }
}

extension View {
    func detailDrawerHost() -> some View { modifier(DetailDrawerHost()) }

    /// For a tile or row that opens `route` in the drawer: focus comes back to it on close.
    func drawerOpener(_ route: DrawerRoute?) -> some View {
        modifier(DrawerOpener(route: route))
    }
}
