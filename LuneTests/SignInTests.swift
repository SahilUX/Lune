import XCTest

/// How requests are signed and what the user reads when a server refuses the sign-in.
final class SignInTests: XCTestCase {
    private func items(_ credential: SubsonicCredential) throws -> [String: String] {
        let builder = SubsonicURLBuilder(serverURL: "https://music.example.com", username: "listener",
                                         credential: credential)
        let url = try builder.buildURL(endpoint: "ping", params: [URLQueryItem(name: "id", value: "1")])
        XCTAssertEqual(url.path, "/rest/ping")
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(Set(query.map(\.name)).count, query.count, "a parameter is sent twice")
        return Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
    }

    /// The spec answers error 43 when `u` comes with `apiKey`.
    func testAPIKeyIsSentAlone() throws {
        let query = try items(.apiKey("key-1"))
        XCTAssertEqual(Set(query.keys), ["apiKey", "v", "c", "f", "id"])
        XCTAssertEqual(query["apiKey"], "key-1")
    }

    func testPasswordIsSentAsASaltedToken() throws {
        let query = try items(.password("secret"))
        XCTAssertEqual(Set(query.keys), ["u", "t", "s", "v", "c", "f", "id"])
        XCTAssertEqual(query["u"], "listener")
        XCTAssertEqual(query["t"]?.count, 32)
        XCTAssertFalse(query.values.contains("secret"))
    }

    func testRefusedSignInMessages() {
        func text(_ code: Int, endpoint: String = "ping", key: Bool) -> String? {
            APIError.fromServer(code: code, message: "server text", endpoint: endpoint, usedAPIKey: key).errorDescription
        }
        let noKeys = "This server doesn't support API key sign-in; use your password."
        XCTAssertEqual(text(40, key: false), "Wrong username or password.")
        XCTAssertEqual(text(44, key: true), "The API key isn't valid.")
        XCTAssertEqual(text(42, key: true), noKeys)
        // An older server ignores `apiKey` and asks for `u`.
        XCTAssertEqual(text(10, key: true), noKeys)
        XCTAssertEqual(text(10, endpoint: "getAlbum", key: true), "server text")
        XCTAssertEqual(text(10, key: false), "server text")
        XCTAssertEqual(text(70, key: true), "server text")
    }

    /// Configs saved before API keys existed, or by a newer build, keep loading.
    func testSavedConfigSignInMethod() throws {
        func method(_ json: String) throws -> AuthMethod {
            try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8)).signInMethod
        }
        XCTAssertEqual(try method(#"{"username":"a","localURL":"http://x"}"#), .password)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":"apiKey"}"#), .apiKey)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":"passkey"}"#), .password)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":7}"#), .password)
    }

    @MainActor
    func testUnencryptedAddressWarning() {
        for address in ["http://192.168.1.10:4533", "HTTP://nas.local", "  http://music.example.com/ ", "http://[fe80::1]:4533"] {
            XCTAssertTrue(PlainHTTPNote.isUnencrypted(address), address)
        }
        for address in ["", "http://", "https://music.example.com", "http://localhost:4533", "http://127.0.0.1", "http://[::1]:4533", "192.168.1.10"] {
            XCTAssertFalse(PlainHTTPNote.isUnencrypted(address), address)
        }
    }

    /// The Server page fills its fields each time it appears, which must not undo unsaved edits.
    @MainActor
    func testServerDraftKeepsUnsavedEdits() {
        let saved = ServerConfig(localURL: "http://192.168.1.10:4533", username: "listener", authMethod: .apiKey)
        let draft = ServerDraft()
        draft.fillOnce(from: saved)
        XCTAssertEqual(draft.localURL, "http://192.168.1.10:4533")
        XCTAssertEqual(draft.signInMethod, .apiKey)
        draft.username = "edited"
        draft.fillOnce(from: saved)
        XCTAssertEqual(draft.username, "edited")
    }

    /// Last.fm's own refusal shows its words; anything else reads as a failed load.
    @MainActor
    func testLastFMFailureMessages() {
        let refused = LastFMLoadErrorView(error: LastFMError.apiError(code: 29, message: "Pro account needed")) {}
        XCTAssertEqual(refused.title, "Last.fm stats are unavailable right now")
        XCTAssertEqual(refused.detail, "Pro account needed")
        let offline = LastFMLoadErrorView(error: URLError(.notConnectedToInternet)) {}
        XCTAssertEqual(offline.title, "Couldn't load from Last.fm")
        XCTAssertFalse(offline.detail.isEmpty)
    }
}
