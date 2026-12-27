import Foundation
import AppKit
import CryptoKit

enum LastFMPeriod: String, CaseIterable {
    case week = "7day"
    case month = "1month"
    case threeMonths = "3month"
    case sixMonths = "6month"
    case year = "12month"
    case overall = "overall"

    var label: String {
        switch self {
        case .week: return "7 Days"
        case .month: return "1 Month"
        case .threeMonths: return "3 Months"
        case .sixMonths: return "6 Months"
        case .year: return "1 Year"
        case .overall: return "All Time"
        }
    }
}

actor LastFMClient {
    static let shared = LastFMClient()

    private let apiKey = LastFMSecrets.apiKey
    private let apiSecret = LastFMSecrets.apiSecret
    private let baseURL = "https://ws.audioscrobbler.com/2.0/"
    private var isAuthenticating = false

    var sessionKey: String? {
        KeychainStore.value(for: .lastfmSessionKey)
    }

    var username: String? {
        get { UserDefaults.standard.string(forKey: "lastfmUsername") }
        set { UserDefaults.standard.set(newValue, forKey: "lastfmUsername") }
    }

    /// An account is connected, but Lune can't read its session, so nothing is scrobbled.
    var needsSignIn: Bool {
        #if DEBUG
        if SnapshotMode.isActive { return false }
        #endif
        return !(username ?? "").isEmpty && sessionKey == nil
    }

    var isAuthenticated: Bool {
        sessionKey != nil && username != nil
    }

    // MARK: - Auth Flow

    func getToken() async throws -> String {
        guard !isAuthenticating else { return "" }
        isAuthenticating = true
        defer { isAuthenticating = false }

        var params: [String: String] = [
            "method": "auth.getToken",
            "api_key": apiKey,
            "format": "json"
        ]
        params["api_sig"] = sign(params, secret: apiSecret)

        let response = try await makeRequest(params, method: "POST")
        guard let token = response["token"] as? String else {
            throw LastFMError.missingToken
        }
        return token
    }

    func openAuthPage(token: String) {
        let urlString = "https://www.last.fm/api/auth/?api_key=\(apiKey)&token=\(token)"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    func getSession(token: String) async throws {
        var params: [String: String] = [
            "method": "auth.getSession",
            "token": token,
            "api_key": apiKey,
            "format": "json"
        ]
        params["api_sig"] = sign(params, secret: apiSecret)

        let response = try await makeRequest(params, method: "POST")
        guard let session = response["session"] as? [String: Any],
              let sessionKey = session["key"] as? String,
              let username = session["name"] as? String else {
            throw LastFMError.invalidSession
        }

        try KeychainStore.set(sessionKey, for: .lastfmSessionKey)
        UserDefaults.standard.removeObject(forKey: StoredSecret.lastfmSessionKey.rawValue)
        self.username = username
    }

    /// True when an older copy of the session is still in the login keychain, nil when the session
    /// couldn't be removed and the account is still connected.
    func disconnect() async -> Bool? {
        let oldCopyLeft = KeychainStore.store(nil, for: .lastfmSessionKey)
        Self.forgetAccount(oldCopyLeft: oldCopyLeft, defaults: .standard)
        return oldCopyLeft
    }

    /// Takes the result of removing the session. While the session is still saved, the account stays
    /// too, or Settings would offer no way to try again.
    static func forgetAccount(oldCopyLeft: Bool?, defaults: UserDefaults) {
        guard oldCopyLeft != nil else { return }
        defaults.removeObject(forKey: "lastfmUsername")
        defaults.set(false, forKey: "lastfmEnabled")
    }

    // MARK: - Stats

    nonisolated func getRecentTracks(limit: Int = 50) async throws -> [[String: Any]] {
        guard let username = UserDefaults.standard.string(forKey: "lastfmUsername") else {
            throw LastFMError.notAuthenticated
        }

        var params: [String: String] = [
            "method": "user.getRecentTracks",
            "user": username,
            "limit": String(limit),
            "api_key": LastFMSecrets.apiKey,
            "format": "json"
        ]
        let apiSecret = LastFMSecrets.apiSecret
        let sorted = params
            .filter { $0.key != "format" && $0.key != "callback" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value)" }
            .joined()
        let toSign = sorted + apiSecret
        let digest = Insecure.MD5.hash(data: toSign.data(using: .utf8) ?? Data())
        let apiSig = digest.map { String(format: "%02hhx", $0) }.joined()

        params["api_sig"] = apiSig

        var components = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LastFMError.decodingFailed
        }

        if let error = json["error"] as? Int {
            throw LastFMError.apiError(code: error, message: json["message"] as? String ?? "Unknown")
        }

        guard let tracks = json["recenttracks"] as? [String: Any],
              let trackArray = tracks["track"] as? [[String: Any]] else {
            throw LastFMError.decodingFailed
        }
        return trackArray
    }

    nonisolated func getTopTracks(period: LastFMPeriod, limit: Int = 50) async throws -> [[String: Any]] {
        guard let username = UserDefaults.standard.string(forKey: "lastfmUsername") else {
            throw LastFMError.notAuthenticated
        }

        var params: [String: String] = [
            "method": "user.getTopTracks",
            "user": username,
            "period": period.rawValue,
            "limit": String(limit),
            "api_key": LastFMSecrets.apiKey,
            "format": "json"
        ]
        let apiSecret = LastFMSecrets.apiSecret
        let sorted = params
            .filter { $0.key != "format" && $0.key != "callback" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value)" }
            .joined()
        let toSign = sorted + apiSecret
        let digest = Insecure.MD5.hash(data: toSign.data(using: .utf8) ?? Data())
        let apiSig = digest.map { String(format: "%02hhx", $0) }.joined()

        params["api_sig"] = apiSig

        var components = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LastFMError.decodingFailed
        }

        if let error = json["error"] as? Int {
            throw LastFMError.apiError(code: error, message: json["message"] as? String ?? "Unknown")
        }

        guard let tracks = json["toptracks"] as? [String: Any],
              let trackArray = tracks["track"] as? [[String: Any]] else {
            throw LastFMError.decodingFailed
        }
        return trackArray
    }

    nonisolated func getTopArtists(period: LastFMPeriod, limit: Int = 50) async throws -> [[String: Any]] {
        guard let username = UserDefaults.standard.string(forKey: "lastfmUsername") else {
            throw LastFMError.notAuthenticated
        }

        var params: [String: String] = [
            "method": "user.getTopArtists",
            "user": username,
            "period": period.rawValue,
            "limit": String(limit),
            "api_key": LastFMSecrets.apiKey,
            "format": "json"
        ]
        let apiSecret = LastFMSecrets.apiSecret
        let sorted = params
            .filter { $0.key != "format" && $0.key != "callback" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value)" }
            .joined()
        let toSign = sorted + apiSecret
        let digest = Insecure.MD5.hash(data: toSign.data(using: .utf8) ?? Data())
        let apiSig = digest.map { String(format: "%02hhx", $0) }.joined()

        params["api_sig"] = apiSig

        var components = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LastFMError.decodingFailed
        }

        if let error = json["error"] as? Int {
            throw LastFMError.apiError(code: error, message: json["message"] as? String ?? "Unknown")
        }

        guard let artists = json["topartists"] as? [String: Any],
              let artistArray = artists["artist"] as? [[String: Any]] else {
            throw LastFMError.decodingFailed
        }
        return artistArray
    }

    nonisolated func getTopAlbums(period: LastFMPeriod, limit: Int = 50) async throws -> [[String: Any]] {
        guard let username = UserDefaults.standard.string(forKey: "lastfmUsername") else {
            throw LastFMError.notAuthenticated
        }

        var params: [String: String] = [
            "method": "user.getTopAlbums",
            "user": username,
            "period": period.rawValue,
            "limit": String(limit),
            "api_key": LastFMSecrets.apiKey,
            "format": "json"
        ]
        let apiSecret = LastFMSecrets.apiSecret
        let sorted = params
            .filter { $0.key != "format" && $0.key != "callback" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value)" }
            .joined()
        let toSign = sorted + apiSecret
        let digest = Insecure.MD5.hash(data: toSign.data(using: .utf8) ?? Data())
        let apiSig = digest.map { String(format: "%02hhx", $0) }.joined()

        params["api_sig"] = apiSig

        var components = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LastFMError.decodingFailed
        }

        if let error = json["error"] as? Int {
            throw LastFMError.apiError(code: error, message: json["message"] as? String ?? "Unknown")
        }

        guard let albums = json["topalbums"] as? [String: Any],
              let albumArray = albums["album"] as? [[String: Any]] else {
            throw LastFMError.decodingFailed
        }
        return albumArray
    }

    // MARK: - Scrobbling

    func updateNowPlaying(song: Song) {
        guard let sessionKey,
              UserDefaults.standard.bool(forKey: "lastfmEnabled") else { return }

        Task {
            await _updateNowPlaying(song: song, sessionKey: sessionKey)
        }
    }

    func scrobble(song: Song, startedAt: Date, duration: Int) {
        guard let sessionKey,
              UserDefaults.standard.bool(forKey: "lastfmEnabled") else { return }

        let elapsedSeconds = Int(Date().timeIntervalSince(startedAt))
        let minPlayedSeconds = min(duration / 2, 240)

        guard elapsedSeconds >= minPlayedSeconds else { return }

        Task {
            await _scrobble(song: song, startedAt: startedAt, sessionKey: sessionKey)
        }
    }

    // MARK: - Private

    private func _updateNowPlaying(song: Song, sessionKey: String) async {
        var params: [String: String] = [
            "method": "track.updateNowPlaying",
            "track": song.title,
            "artist": song.artist,
            "album": song.album,
            "duration": String(song.duration),
            "api_key": apiKey,
            "sk": sessionKey,
            "format": "json"
        ]
        params["api_sig"] = sign(params, secret: apiSecret)

        _ = try? await makeRequest(params, method: "POST")
    }

    private func _scrobble(song: Song, startedAt: Date, sessionKey: String) async {
        var params: [String: String] = [
            "method": "track.scrobble",
            "track": song.title,
            "artist": song.artist,
            "album": song.album,
            "timestamp": String(Int(startedAt.timeIntervalSince1970)),
            "api_key": apiKey,
            "sk": sessionKey,
            "format": "json"
        ]
        params["api_sig"] = sign(params, secret: apiSecret)

        _ = try? await makeRequest(params, method: "POST")
    }

    private func makeRequest(
        _ params: [String: String],
        method: String
    ) async throws -> [String: Any] {
        var request: URLRequest
        if method == "POST" {
            // Write calls carry the session key and signature, so they go in the body, not the URL.
            request = URLRequest(url: URL(string: baseURL)!)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Self.formEncode(params).data(using: .utf8)
        } else {
            var components = URLComponents(string: baseURL)!
            components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
            request = URLRequest(url: components.url!)
            request.httpMethod = method
        }

        let (data, _) = try await URLSession.shared.data(for: request)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LastFMError.decodingFailed
        }

        if let error = json["error"] as? Int {
            throw LastFMError.apiError(code: error, message: json["message"] as? String ?? "Unknown")
        }

        return json
    }

    /// `application/x-www-form-urlencoded`. Unlike URLComponents, this also escapes `&`, `=` and `+`
    /// inside values, which titles and artist names often contain.
    private static func formEncode(_ params: [String: String]) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        func esc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        return params.map { "\(esc($0.key))=\(esc($0.value))" }.joined(separator: "&")
    }

    private func sign(_ params: [String: String], secret: String) -> String {
        let sorted = params
            .filter { $0.key != "format" && $0.key != "callback" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value)" }
            .joined()

        let toSign = sorted + secret
        let digest = Insecure.MD5.hash(data: toSign.data(using: .utf8) ?? Data())
        return digest.map { String(format: "%02hhx", $0) }.joined()
    }
}

enum LastFMError: Error, LocalizedError {
    case missingToken
    case invalidSession
    case decodingFailed
    case apiError(code: Int, message: String)
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Failed to obtain Last.fm token"
        case .invalidSession:
            return "Failed to create Last.fm session"
        case .decodingFailed:
            return "Failed to decode Last.fm response"
        case .apiError(let code, let message):
            return "Last.fm error \(code): \(message)"
        case .notAuthenticated:
            return "Not authenticated with Last.fm"
        }
    }
}
