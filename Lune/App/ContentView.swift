import SwiftUI
import AppKit

/// Where the main window is. The app menu's About and Settings commands set it too.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()
    var selection: SidebarItem? = .albums
    /// Bumped by the app menu's About and Settings: the main window closes any player overlay.
    private(set) var revealRequest = 0
    private init() {}

    /// Shows a page from the app menu: selects it and asks the window to uncover it.
    func reveal(_ item: SidebarItem) {
        selection = item
        revealRequest += 1
    }
}

struct ContentView: View {
    @Environment(LibraryStore.self) private var library
    @Bindable private var router = AppRouter.shared
    /// The page behind the drawer. A sidebar playlist opens as a drawer over it, so this is
    /// the last selection that wasn't a playlist.
    @State private var collectionItem: SidebarItem = .albums
    /// Bumped by Find (Cmd-F) to put keyboard focus in the search field.
    @State private var searchFocusRequest = 0
    @State private var showNowPlaying = false
    @State private var showFullPlayer = false
    @State private var maxWindowSize = ScreenLimits.maxWindowSize
    @State private var drawer = DrawerModel()
    @State private var asksForLastFMSignIn = false

    var body: some View {
        Group {
            if library.serverConfig == nil {
                if router.selection == .about {
                    // About Lune from the app menu before a server is set up.
                    AboutView { router.selection = .albums }
                } else {
                    OnboardingView()
                }
            } else {
                mainLayout
            }
        }
        .overlay {
            if showNowPlaying && !showFullPlayer {
                NowPlayingView(isShowing: $showNowPlaying, openFullPlayer: openFullPlayer)
                    .transition(.opacity)
            }
        }
        .overlay {
            if showFullPlayer {
                FullPlayerView(isShowing: $showFullPlayer)
                    .transition(.opacity)
            }
        }
        .onChange(of: router.revealRequest) { _, _ in revealPage() }
        .alert("Couldn't add to the playlist", isPresented: Binding(
            get: { library.playlistAddError != nil },
            set: { if !$0 { library.playlistAddError = nil } }
        ), presenting: library.playlistAddError) { _ in
            Button("OK", role: .cancel) {}
        } message: {
            Text($0)
        }
        .environment(drawer)
        .environment(\.isDrawerCovered, isPlayerOverlayShown)
        .focusedSceneValue(\.showSearch, library.serverConfig == nil ? nil : ShowSearchAction { showSearch() })
        .luneWindowStyle()
        .animation(.easeInOut(duration: 0.25), value: showNowPlaying)
        .animation(.easeInOut(duration: 0.25), value: showFullPlayer)
        .frame(minWidth: 900, maxWidth: maxWindowSize.width, minHeight: 600, maxHeight: maxWindowSize.height)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            maxWindowSize = ScreenLimits.maxWindowSize
        }
        .background(WindowAccessor { MainWindow.shared.attach($0) })
        // The full player owns native full screen: opening it enters, closing it leaves.
        .onChange(of: showFullPlayer) { _, isFullPlayer in
            #if DEBUG
            if SnapshotMode.isActive { return }
            #endif
            MainWindow.shared.setFullScreen(isFullPlayer)
            // Return to expanded player
            if !isFullPlayer { showNowPlaying = true }
        }
        .onAppear {
            #if DEBUG
            if let scenario = SnapshotState.current {
                router.selection = scenario.sidebarItem
                showNowPlaying = [.expanded, .record, .lyrics, .noLyrics].contains(scenario)
                showFullPlayer = scenario == .full
                if scenario.sidebarItem == .search { searchFocusRequest += 1 }
                // Open after the sidebar change above, which closes the drawer, has been handled.
                if let route = scenario.drawerRoute, let first = route.first {
                    DispatchQueue.main.async {
                        drawer.open(first)
                        for next in route.dropFirst() { drawer.push(next) }
                    }
                }
            }
            #endif
            // The page follows the router, which outlives this view (the app menu sets it too).
            select(router.selection)
            // The user left full screen themselves (green button, Ctrl-Cmd-F).
            MainWindow.shared.onUnrequestedExit = {
                withAnimation(.easeInOut(duration: 0.25)) { showFullPlayer = false }
            }
        }
        // A bare F opens the full player. Only a bare F: Cmd-F (Find) and other modified
        // shortcuts, and typing an F into a text field, pass through untouched.
        .onKeyPress(phases: .down) { press in
            guard press.characters.lowercased() == "f",
                  press.modifiers.isDisjoint(with: [.command, .control, .option, .shift]),
                  !isEditingText,
                  library.serverConfig != nil,
                  !showFullPlayer else { return .ignored }
            openFullPlayer()
            return .handled
        }
    }

    /// The app menu asked for About or Settings: close the player overlays so the page shows.
    private func revealPage() {
        if showFullPlayer { showFullPlayer = false }
        showNowPlaying = false
    }

    private var isPlayerOverlayShown: Bool { showNowPlaying || showFullPlayer }

    /// True while a text field or text view has keyboard focus in the key window.
    private var isEditingText: Bool {
        NSApp.keyWindow?.firstResponder is NSText
    }

    private func openFullPlayer() {
        showFullPlayer = true
    }

    /// Find: shows the Search page and focuses its field, closing any player overlay first.
    private func showSearch() {
        if showFullPlayer { showFullPlayer = false }
        showNowPlaying = false
        router.selection = .search
        searchFocusRequest += 1
    }

    /// Sidebar selection: a playlist opens over the current collection; anything else
    /// becomes the collection and closes the drawer.
    private func select(_ item: SidebarItem?) {
        switch item {
        case .playlist(let id):
            if drawer.root != .playlist(id) { drawer.open(.playlist(id)) }
        case let item?:
            collectionItem = item
            drawer.close()
        case nil:
            drawer.close()
        }
    }

    // MARK: - Layout

    private var mainLayout: some View {
        HStack(spacing: 0) {
            SidebarView(selection: $router.selection)
            Group {
                switch collectionItem {
                case .settings: SettingsView()
                case .about: AboutView()
                default: destinationView(for: collectionItem)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LuneColor.ground)
            // Details open in a drawer over any page (a sidebar playlist can be opened from
            // Settings too); the playback bar stays usable below.
            .detailDrawerHost()
            // An inset (not an overlay) so scrollable content, and a page's pinned dock,
            // stop above the floating bar.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                NowPlayingBar(showNowPlaying: $showNowPlaying)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .padding(.top, 4)
                    .background(LuneColor.ground)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        // The selection may have been set before this layout existed (the app menu's About
        // or Settings while connecting).
        .onAppear { select(router.selection) }
        .onChange(of: router.selection) { _, item in select(item) }
        // A playlist stays selected only while its drawer is open. When the drawer closes (Esc,
        // Back, clicking outside), the selection goes back to the collection behind it.
        .onChange(of: drawer.root) { _, root in
            guard case .playlist(let id)? = router.selection, root != .playlist(id) else { return }
            router.selection = collectionItem
        }
        .task {
            guard UserDefaults.standard.bool(forKey: "lastfmEnabled") else { return }
            asksForLastFMSignIn = await LastFMClient.shared.needsSignIn
        }
        .alert("Sign in to Last.fm again", isPresented: $asksForLastFMSignIn) {
            Button("Open Settings") { router.selection = .settings }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Lune couldn't read your saved Last.fm session, so it isn't scrobbling. Sign in again in Settings > Last.fm.")
        }
        // Hidden behind a player overlay: out of the keyboard loop and the accessibility tree.
        .disabled(isPlayerOverlayShown)
        .accessibilityHidden(isPlayerOverlayShown)
    }

    @ViewBuilder
    private func destinationView(for item: SidebarItem) -> some View {
        switch item {
        case .search:    SearchView(focusRequest: searchFocusRequest)
        case .artists:   ArtistListView()
        case .albums:    AlbumGridView()
        case .songs:     SongListView()
        case .genres:    GenreListView()
        case .favorites: FavoritesView()
        case .lastFMStats: LastFMStatsView()
        // Playlists open in the drawer and never become the collection; Albums is a fallback.
        case .playlist, .settings, .about: AlbumGridView()
        }
    }
}


// MARK: - Find command

/// Shows the Search page and focuses its field. Published by the main window so the Find
/// menu command can reach it; nil (and the command disabled) before a server is set up.
struct ShowSearchAction {
    let perform: @MainActor () -> Void
    @MainActor func callAsFunction() { perform() }
}

private struct ShowSearchKey: FocusedValueKey {
    typealias Value = ShowSearchAction
}

extension FocusedValues {
    var showSearch: ShowSearchAction? {
        get { self[ShowSearchKey.self] }
        set { self[ShowSearchKey.self] = newValue }
    }
}

// MARK: - Main window

/// Finds the NSWindow hosting a SwiftUI view.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = HostView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class HostView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }
}

// MARK: - Full-screen bookkeeping

/// Pure bookkeeping for native full screen, kept free of AppKit so it can be tested.
///
/// Full screen is a transition that takes a second or so, during which AppKit ignores a
/// second toggle. This remembers what the full player wants and applies it once the
/// current transition has finished, so the window and the UI can't end up disagreeing.
struct FullScreenState {
    /// What the caller should do after an event.
    struct Step: Equatable {
        var toggle = false
        /// The user left full screen themselves while the full player still wanted it.
        var userLeft = false
    }

    private(set) var isFullScreen = false
    private(set) var isTransitioning = false
    private(set) var wantsFullScreen = false
    /// Whether the full player put the window into full screen (so it should take it out again).
    private var playerOwnsFullScreen = false
    private var exitWasUnrequested = false

    init(isFullScreen: Bool = false) { self.isFullScreen = isFullScreen }

    mutating func request(_ wanted: Bool) -> Step {
        if wanted {
            // Already full screen (the user's own doing)? Leave it as found when the player closes.
            playerOwnsFullScreen = !isFullScreen
            wantsFullScreen = true
        } else {
            wantsFullScreen = isFullScreen && !playerOwnsFullScreen
            playerOwnsFullScreen = false
        }
        return reconcile()
    }

    mutating func willEnter() { isTransitioning = true }

    mutating func willExit() {
        isTransitioning = true
        // Leaving while the player still wants full screen means the user did it, not us.
        exitWasUnrequested = wantsFullScreen
    }

    mutating func didEnter() -> Step { finish(isFullScreen: true) }
    mutating func didExit() -> Step { finish(isFullScreen: false) }

    private mutating func finish(isFullScreen full: Bool) -> Step {
        isFullScreen = full
        isTransitioning = false
        if !full, exitWasUnrequested {
            exitWasUnrequested = false
            wantsFullScreen = false
            playerOwnsFullScreen = false
            return Step(userLeft: true)
        }
        return reconcile()
    }

    private func reconcile() -> Step {
        Step(toggle: !isTransitioning && isFullScreen != wantsFullScreen)
    }
}

// MARK: - Main window

/// The one main window. Feeds AppKit's full-screen notifications to `FullScreenState`.
@MainActor
final class MainWindow {
    static let shared = MainWindow()
    /// The main window's scene, for reopening it after it was closed.
    static let sceneID = "main"

    private(set) weak var window: NSWindow?

    /// Called when the user leaves full screen themselves while the full player wants it.
    var onUnrequestedExit: (() -> Void)?

    private var tokens: [NSObjectProtocol] = []
    private var state = FullScreenState()

    func attach(_ window: NSWindow) {
        guard self.window !== window else { return }
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens.removeAll()

        self.window = window
        state = FullScreenState(isFullScreen: window.styleMask.contains(.fullScreen))

        func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (MainWindow) -> Void) {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { handler(self) } }
            })
        }
        observe(NSWindow.willEnterFullScreenNotification) { $0.state.willEnter() }
        observe(NSWindow.willExitFullScreenNotification) { $0.state.willExit() }
        observe(NSWindow.didEnterFullScreenNotification) { $0.apply($0.state.didEnter()) }
        observe(NSWindow.didExitFullScreenNotification) { $0.apply($0.state.didExit()) }
    }

    func setFullScreen(_ wanted: Bool) {
        apply(state.request(wanted))
    }

    private func apply(_ step: FullScreenState.Step) {
        if step.toggle { window?.toggleFullScreen(nil) }
        if step.userLeft { onUnrequestedExit?() }
    }
}

/// Bounds for the window: never bigger than the displays it can be on. Without a cap, a layout
/// that asks for unlimited width gets it (we saw a 100000pt-wide window).
enum ScreenLimits {
    static var maxWindowSize: CGSize {
        let all = NSScreen.screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        return all.isNull ? CGSize(width: 8000, height: 6000) : all.size
    }
}
