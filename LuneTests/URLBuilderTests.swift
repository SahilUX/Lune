import XCTest

/// The address a request goes to, and how its query is escaped.
final class URLBuilderTests: XCTestCase {
    private func url(_ address: String, username: String = "listener",
                     credential: SubsonicCredential = .password("secret"),
                     params: [URLQueryItem] = []) throws -> URL {
        try SubsonicURLBuilder(serverURL: address, username: username, credential: credential)
            .buildURL(endpoint: "ping", params: params)
    }

    private func components(_ url: URL) throws -> URLComponents {
        try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
    }

    private func assertAddress(_ address: String, calls expected: String,
                               file: StaticString = #filePath, line: UInt = #line) throws {
        for credential in [SubsonicCredential.password("secret"), .apiKey("key-1")] {
            let built = try url(address, credential: credential).absoluteString
            XCTAssertEqual(String(built.prefix { $0 != "?" }), expected, file: file, line: line)
        }
    }

    func testAddressWithoutAPath() throws {
        try assertAddress("https://example.com", calls: "https://example.com/rest/ping")
        try assertAddress("https://example.com/", calls: "https://example.com/rest/ping")
        try assertAddress("http://192.168.1.10:4533", calls: "http://192.168.1.10:4533/rest/ping")
    }

    func testAddressWithAPath() throws {
        try assertAddress("https://example.com/navidrome", calls: "https://example.com/navidrome/rest/ping")
        try assertAddress("https://example.com/navidrome/", calls: "https://example.com/navidrome/rest/ping")
        try assertAddress("https://example.com/a/b//", calls: "https://example.com/a/b/rest/ping")
        try assertAddress("https://example.com:8443/navidrome", calls: "https://example.com:8443/navidrome/rest/ping")
        try assertAddress(" https://example.com/navidrome/ ", calls: "https://example.com/navidrome/rest/ping")
    }

    func testWebPlayerAndAPIEndingsAreDropped() throws {
        for address in ["https://example.com/app", "https://example.com/app/",
                        "https://example.com/app/#/login", "https://example.com/rest"] {
            try assertAddress(address, calls: "https://example.com/rest/ping")
            XCTAssertNil(try components(url(address)).fragment, address)
        }
        try assertAddress("https://example.com/navidrome/app/", calls: "https://example.com/navidrome/rest/ping")
        try assertAddress("https://example.com/myapp", calls: "https://example.com/myapp/rest/ping")
    }

    func testEncodedCharactersInThePathAreKept() throws {
        try assertAddress("https://example.com/my%20music%2Fbox", calls: "https://example.com/my%20music%2Fbox/rest/ping")
    }

    func testPlusIsEscapedOnce() throws {
        let name = "me+music@example.com"
        let params = [URLQueryItem(name: "name", value: "a+b c %2B & d=e")]
        for credential in [SubsonicCredential.password("secret"), .apiKey("key+1")] {
            let built = try components(url("https://example.com", username: name, credential: credential, params: params))
            let query = try XCTUnwrap(built.percentEncodedQuery)
            XCTAssertFalse(query.contains("+"), query)
            XCTAssertTrue(query.contains("name=a%2Bb%20c%20%252B%20%26%20d%3De"), query)
            let values = Dictionary(uniqueKeysWithValues: (built.queryItems ?? []).map { ($0.name, $0.value) })
            XCTAssertEqual(values["name"], "a+b c %2B & d=e")
            switch credential {
            case .password: XCTAssertEqual(values["u"], name)
            case .apiKey: XCTAssertEqual(values["apiKey"], "key+1")
            }
        }
    }
}
