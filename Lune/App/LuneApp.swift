import SwiftUI

@main
struct LuneApp: App {
    @NSApplicationDelegateAdaptor(LuneAppDelegate.self) private var appDelegate
    @State private var playerEngine = PlayerEngine.shared
    @State private var libraryStore: LibraryStore
    @AppStorage("menuBarEnabled") private var menuBarEnabled = true

    init() {
        // Before anything reads a secret.
        #if DEBUG
        if !SnapshotMode.isActive { KeychainStore.migrateFromUserDefaults() }
        #else
        KeychainStore.migrateFromUserDefaults()
        #endif
        // Older builds let URLSession cache signed request URLs in Cache.db. Lune keeps its own
        // image and track caches and no longer uses the shared URL cache, so empty it.
        Task.detached(priority: .utility) { URLCache.shared.removeAllCachedResponses() }
        _libraryStore = State(initialValue: LibraryStore.shared)
        LuneFont.register()
    }

    /// Passing `$menuBarEnabled` straight to `isInserted` loses the first switch-off after
    /// launch: MenuBarExtra writes `true` back. A get/set binding over the same value doesn't.
    private var menuBarInserted: Binding<Bool> {
        Binding(get: { menuBarEnabled }, set: { menuBarEnabled = $0 })
    }

    var body: some Scene {
        WindowGroup(id: MainWindow.sceneID) {
            ContentView()
                .environment(playerEngine)
                .environment(libraryStore)
                .modifier(SnapshotHostModifier())
        }
        .defaultSize(width: 1100, height: 720)
        // Lune draws its own sidebar and top bar (design.md 1f.2, 1f.3); the window buttons sit
        // over the top of the sidebar.
        .windowStyle(.hiddenTitleBar)
        .commands {
            AboutCommands(library: libraryStore)
            // One window: the sidebar selection is shared app state.
            CommandGroup(replacing: .newItem) {}
            SearchCommands()
            PlaybackCommands()
        }

        MenuBarExtra("Lune", systemImage: "music.note", isInserted: menuBarInserted) {
            MenuBarPlayerView()
                .environment(playerEngine)
                .environment(libraryStore)
                .luneWindowStyle()
        }
        .menuBarExtraStyle(.window)
    }
}
