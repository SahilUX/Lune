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
    var error: String?

    private static let log = Logger(subsystem: "com.sahil.lune", category: "LibraryStore")

    private init() {
        loadServerConfig()
    }

    // MARK: - Server Config

    /// Writes the secret to the Keychain first. Only when that works is the config saved and
    /// the client pointed at it, so a failed save leaves the previous working setup in place.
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
        switch credential {
        case .password(let password):
            try KeychainStore.set(password, for: .serverPassword)
            defaults.removeObject(forKey: StoredSecret.serverPassword.rawValue)
            // The config now says "password", so a leftover API key is unused. Clearing it is
            // tidy-up, not a requirement.
            do {
                try KeychainStore.delete(.serverAPIKey)
            } catch {
                Self.log.error("Couldn't remove the old API key: \(String(describing: error), privacy: .public)")
            }
        case .apiKey(let key):
            // The saved password is left alone.
            try KeychainStore.set(key, for: .serverAPIKey)
            defaults.removeObject(forKey: StoredSecret.serverAPIKey.rawValue)
        }
        let data = try JSONEncoder().encode(config)
        defaults.set(data, forKey: "serverConfig")
        serverConfig = config
        Task { await SubsonicClient.shared.configure(config: config, credential: credential) }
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

    /// Points the client back at the saved server, e.g. after Settings tried other credentials.
    func restoreSavedServerConfig() {
        guard let config = serverConfig else { return }
        let credential = Self.credential(for: config)
        Task { await SubsonicClient.shared.configure(config: config, credential: credential) }
    }

    private func loadServerConfig() {
        guard let data = UserDefaults.standard.data(forKey: "serverConfig"),
              let config = try? JSONDecoder().decode(ServerConfig.self, from: data) else { return }
        serverConfig = config
        let credential = Self.credential(for: config)
        Task { await SubsonicClient.shared.configure(config: config, credential: credential) }
    }

    // MARK: - Library Loading

    func loadLibrary() async {
        guard serverConfig != nil else { return }
        await MainActor.run { isLoading = true; error = nil }
        do {
            async let artistsTask = SubsonicClient.shared.getArtists()
            async let albumsTask = loadAllAlbums()
            async let playlistsTask = SubsonicClient.shared.getPlaylists()
            async let songsTask = SubsonicClient.shared.getAllSongs()
            async let starredTask = SubsonicClient.shared.getStarred()
            let (a, al, pl, s, st) = try await (artistsTask, albumsTask, playlistsTask, songsTask, starredTask)
            await MainActor.run {
                artists = a
                albums = al
                playlists = pl
                songs = s
                starredSongs = st
                isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                isLoading = false
            }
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
        if let updated = try? await SubsonicClient.shared.getStarred() {
            await MainActor.run { starredSongs = updated }
        }
    }

    func refreshPlaylists() async {
        guard serverConfig != nil else { return }
        if let updated = try? await SubsonicClient.shared.getPlaylists() {
            await MainActor.run { playlists = updated }
        }
    }

}
