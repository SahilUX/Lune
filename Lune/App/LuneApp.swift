import SwiftUI

@main
struct LuneApp: App {
    @State private var playerEngine = PlayerEngine.shared
    @State private var libraryStore: LibraryStore

    init() {
        // Before anything reads a secret.
        KeychainStore.migrateFromUserDefaults()
        // Older builds let URLSession cache signed request URLs in Cache.db. Lune keeps its own
        // image and track caches and no longer uses the shared URL cache, so empty it.
        Task.detached(priority: .utility) { URLCache.shared.removeAllCachedResponses() }
        _libraryStore = State(initialValue: LibraryStore.shared)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(playerEngine)
                .environment(libraryStore)
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            AboutCommands()
            PlaybackCommands()
        }

        Window("About Lune", id: AboutWindow.id) {
            AboutView()
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environment(libraryStore)
        }

        MenuBarExtra("Lune", systemImage: "music.note") {
            MenuBarPlayerView()
                .environment(playerEngine)
        }
        .menuBarExtraStyle(.window)
    }
}
