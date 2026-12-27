import Foundation
import Observation
import os

@Observable
@MainActor
final class LibraryStore {
    static let shared: LibraryStore = {
        MainActor.assumeIsolated { LibraryStore() }
    }()

    var serverConfig: ServerConfig?
    var artists: [Artist] = []
    var albums: [Album] = []
    var songs: [Song] = []
    var starredSongs: [Song] = []
    var playlists: [Playlist] = []
    var isLoading = false
    /// Why the last library load failed, in words for the user. Nil while loading and after a success.
    var error: String?
    /// The saved server has no password or API key that Lune can read, so the user has to enter it again.
    private(set) var needsSignIn = false
    /// Why the last Add to Playlist failed. Held here because the row whose menu started it can go away.
    var playlistAddError: String?
    /// Old logins still in the login keychain. Kept until Lune quits, because the removal can happen
    /// during onboarding, before the Settings page that names them is open.
    var leftoverSecrets = LeftoverSecrets()
    private var loadTask: Task<Void, Never>?

    private static let log = Logger(subsystem: "com.sahil.lune", category: "LibraryStore")

    private init() {
        loadServerConfig()
    }

    // MARK: - Server Config

    /// Saves in an order that keeps the old setup working if any step fails: the new secret
    /// goes to the Keychain, then the config to UserDefaults, and only then is the credential
    /// the new config no longer uses removed. Nothing is reconfigured until all of that works.
    func saveServerConfig(_ entered: ServerConfig, credential: SubsonicCredential) throws {
        let defaults = UserDefaults.standard
        // The sign-in method saved with the config always matches the credential being saved.
        let method: AuthMethod
        switch credential {
        case .password: method = .password
        case .apiKey: method = .apiKey
        }
        let config = ServerConfig(localURL: entered.localURL, remoteURL: entered.remoteURL,
                                  username: entered.username, authMethod: method)
        let data = try JSONEncoder().encode(config)  // before any write, so it can't fail midway

        // 1. The new secret.
        switch credential {
        case .password(let password):
            try KeychainStore.set(password, for: .serverPassword)
            leftoverSecrets.saved(.serverPassword)
        case .apiKey(let key):
            try KeychainStore.set(key, for: .serverAPIKey)
            leftoverSecrets.saved(.serverAPIKey)
        }

        // 2. The config.
        let previous = serverConfig
        defaults.set(data, forKey: "serverConfig")
        serverConfig = config

        // 3. Clean-up. The config is already saved, so a failure here is logged, not thrown.
        switch credential {
        case .password:
            defaults.removeObject(forKey: StoredSecret.serverPassword.rawValue)
            removeSecret(.serverAPIKey)  // unused now that the config says "password"
        case .apiKey:
            defaults.removeObject(forKey: StoredSecret.serverAPIKey.rawValue)
            // Same server and username: keep the password so the user can switch back.
            // Otherwise drop it, so an older build can't send it to the wrong server.
            let sameServer = previous.map {
                $0.localURL == config.localURL && $0.remoteURL == config.remoteURL && $0.username == config.username
            } ?? false
            if !sameServer {
                removeSecret(.serverPassword)
                defaults.removeObject(forKey: StoredSecret.serverPassword.rawValue)
            }
        }
        let reload = needsSignIn
        needsSignIn = false
        Task {
            await SubsonicClient.shared.configure(config: config, credential: credential)
            if reload { await loadLibrary() }
        }
    }

    private func removeSecret(_ secret: StoredSecret) {
        do {
            leftoverSecrets.removed(secret, oldCopyLeft: try KeychainStore.delete(secret))
        } catch {
            Self.log.error("Couldn't remove \(secret.rawValue, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// What a saved server signs in with. Only `authMethod` decides, so a stale item in the
    /// Keychain never switches the mode. Configs saved before API keys existed have no
    /// `authMethod` and use the password, as they always did.
    static func credential(for config: ServerConfig) -> SubsonicCredential {
        switch config.signInMethod {
        case .password:
            return .password(KeychainStore.value(for: .serverPassword) ?? "")
        case .apiKey:
            return .apiKey(KeychainStore.value(for: .serverAPIKey) ?? "")
        }
    }

    private static func isEmpty(_ credential: SubsonicCredential) -> Bool {
        switch credential {
        case .password(let secret), .apiKey(let secret): secret.isEmpty
        }
    }

    /// Points the client back at the saved server, e.g. after Settings tried other credentials.
    func restoreSavedServerConfig() {
        guard let config = serverConfig else { return }
        let credential = Self.credential(for: config)
        Task { await SubsonicClient.shared.configure(config: config, credential: credential) }
    }

    private func loadServerConfig() {
        #if DEBUG
        if SnapshotMode.isActive { return }
        #endif
        guard let data = UserDefaults.standard.data(forKey: "serverConfig"),
              let config = try? JSONDecoder().decode(ServerConfig.self, from: data) else { return }
        serverConfig = config
        let credential = Self.credential(for: config)
        needsSignIn = Self.isEmpty(credential)
        Task { await SubsonicClient.shared.configure(config: config, credential: credential) }
    }

    // MARK: - Library Loading

    /// Replaces any load still running. The work has its own task, so a page that goes away
    /// while it waits doesn't cancel the load for the other pages.
    func loadLibrary() async {
        #if DEBUG
        if SnapshotMode.isActive { return }  // fixtures are set by the snapshot driver
        #endif
        guard let serverConfig else { return }
        if needsSignIn {
            // The Keychain may have been locked at launch, so look again.
            let credential = Self.credential(for: serverConfig)
            guard !Self.isEmpty(credential) else {
                let secret = serverConfig.signInMethod == .apiKey ? "API key" : "password"
                error = "Lune couldn't read your saved \(secret). In Settings > Server, enter it and choose Save."
                return
            }
            needsSignIn = false
            await SubsonicClient.shared.configure(config: serverConfig, credential: credential)
        }
        loadTask?.cancel()
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    private func performLoad() async {
        guard !Task.isCancelled else { return }
        isLoading = true
        error = nil
        do {
            async let artistsTask = SubsonicClient.shared.getArtists()
            async let albumsTask = loadAllAlbums()
            async let playlistsTask = SubsonicClient.shared.getPlaylists()
            async let songsTask = SubsonicClient.shared.getAllSongs()
            async let starredTask = SubsonicClient.shared.getStarred()
            let (a, al, pl, s, st) = try await (artistsTask, albumsTask, playlistsTask, songsTask, starredTask)
            // Superseded: the newer load owns the state.
            guard !Task.isCancelled else { return }
            artists = a
            albums = al
            playlists = pl
            songs = s
            starredSongs = st
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    /// The server caps a page at 500 albums, so keep asking until a page comes back short.
    private func loadAllAlbums() async throws -> [Album] {
        let pageSize = 500
        var all: [Album] = []
        while true {
            let page = try await SubsonicClient.shared.getAlbumList(
                type: .alphabeticalByName, size: pageSize, offset: all.count)
            all.append(contentsOf: page)
            if page.count < pageSize { return all }
        }
    }

    func refreshStarred() async {
        #if DEBUG
        if SnapshotMode.isActive { return }
        #endif
        if let updated = try? await SubsonicClient.shared.getStarred() {
            await MainActor.run { starredSongs = updated }
        }
    }

    func add(_ song: Song, to playlist: Playlist) async {
        do {
            try await SubsonicClient.shared.updatePlaylist(id: playlist.id, songIdsToAdd: [song.id])
            await refreshPlaylists()
        } catch {
            playlistAddError = "“\(song.title)” wasn't added to “\(playlist.name)”. \(error.localizedDescription)"
        }
    }

    func refreshPlaylists() async {
        #if DEBUG
        if SnapshotMode.isActive { return }
        #endif
        guard serverConfig != nil else { return }
        if let updated = try? await SubsonicClient.shared.getPlaylists() {
            await MainActor.run { playlists = updated }
        }
    }

}
