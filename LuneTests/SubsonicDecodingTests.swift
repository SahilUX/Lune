import XCTest

/// Decodes hand-written Subsonic and OpenSubsonic responses with the app's own types, the same
/// way `SubsonicClient` does. The fixtures are bundled with the tests.
final class SubsonicDecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, fixture: String,
                                      file: StaticString = #filePath, line: UInt = #line) throws -> SubsonicResponse<T> {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: fixture, withExtension: "json"),
                                "missing fixture \(fixture).json", file: file, line: line)
        return try JSONDecoder().decode(SubsonicEnvelope<T>.self, from: Data(contentsOf: url)).subsonicResponse
    }

    func testAlbumList() throws {
        let response = try decode(AlbumListResult.self, fixture: "getAlbumList2")
        XCTAssertEqual(response.status, "ok")
        XCTAssertEqual(response.version, "1.16.1")
        XCTAssertNil(response.error)

        let albums = try XCTUnwrap(response.data?.albumList2.album)
        XCTAssertEqual(albums.map(\.id), ["album-1", "album-2"])

        let full = albums[0]
        XCTAssertEqual(full.name, "First Example Album")
        XCTAssertEqual(full.artist, "Example Artist")
        XCTAssertEqual(full.artistId, "artist-1")
        XCTAssertEqual(full.coverArtId, "al-album-1")
        XCTAssertEqual(full.songCount, 2)
        XCTAssertEqual(full.duration, 425)
        XCTAssertEqual(full.year, 2001)
        XCTAssertEqual(full.genre, "Ambient")
        XCTAssertTrue(full.isStarred)
        XCTAssertEqual(full.songs, [])

        // Only the required fields: the rest take the app's defaults.
        let bare = albums[1]
        XCTAssertEqual(bare.artist, "Unknown Artist")
        XCTAssertEqual(bare.artistId, "")
        XCTAssertEqual(bare.songCount, 0)
        XCTAssertEqual(bare.duration, 0)
        XCTAssertNil(bare.coverArtId)
        XCTAssertNil(bare.year)
        XCTAssertNil(bare.genre)
        XCTAssertFalse(bare.isStarred)
    }

    func testAlbumWithSongs() throws {
        let response = try decode(AlbumResult.self, fixture: "getAlbum")
        let album = try XCTUnwrap(response.data?.album)
        XCTAssertEqual(album.id, "album-1")
        XCTAssertEqual(album.songs.map(\.id), ["song-1", "song-2"])

        let full = album.songs[0]
        XCTAssertEqual(full.title, "Opening Example")
        XCTAssertEqual(full.artist, "Example Artist")
        XCTAssertEqual(full.album, "First Example Album")
        XCTAssertEqual(full.albumId, "album-1")
        XCTAssertEqual(full.duration, 245)
        XCTAssertEqual(full.formattedDuration, "4:05")
        XCTAssertEqual(full.trackNumber, 1)
        XCTAssertEqual(full.discNumber, 1)
        XCTAssertEqual(full.year, 2001)
        XCTAssertEqual(full.coverArtId, "mf-song-1")
        XCTAssertEqual(full.contentType, "audio/flac")
        XCTAssertEqual(full.suffix, "flac")
        XCTAssertEqual(full.transcodedContentType, "audio/ogg")
        XCTAssertEqual(full.transcodedSuffix, "opus")
        XCTAssertEqual(full.bitRate, 912)
        XCTAssertEqual(full.size, 3_000_000_000, "larger than a 32-bit integer")
        XCTAssertTrue(full.isStarred)

        let bare = album.songs[1]
        XCTAssertEqual(bare.artist, "Unknown Artist")
        XCTAssertEqual(bare.album, "Unknown Album")
        XCTAssertEqual(bare.albumId, "")
        XCTAssertEqual(bare.duration, 0)
        XCTAssertNil(bare.trackNumber)
        XCTAssertNil(bare.size)
        XCTAssertFalse(bare.isStarred)
    }

    func testSearch() throws {
        let response = try decode(SearchResult3.self, fixture: "search3")
        let result = try XCTUnwrap(response.data?.searchResult3)

        let artist = try XCTUnwrap(result.artist?.first)
        XCTAssertEqual(artist.id, "artist-1")
        XCTAssertEqual(artist.name, "Example Artist")
        XCTAssertEqual(artist.albumCount, 2)
        XCTAssertEqual(artist.coverArtId, "ar-artist-1")
        XCTAssertEqual(artist.albums, [])

        XCTAssertEqual(result.album?.map(\.id), ["album-1"])
        XCTAssertEqual(result.song?.map(\.id), ["song-1"])
    }

    /// A search that matches nothing leaves the arrays out altogether.
    func testEmptySearch() throws {
        let response = try decode(SearchResult3.self, fixture: "search3-empty")
        let result = try XCTUnwrap(response.data?.searchResult3)
        XCTAssertNil(result.artist)
        XCTAssertNil(result.album)
        XCTAssertNil(result.song)
    }

    func testErrorResponse() throws {
        let response = try decode(AlbumResult.self, fixture: "error")
        XCTAssertEqual(response.status, "failed")
        XCTAssertNil(response.data)

        let error = try XCTUnwrap(response.error)
        XCTAssertEqual(error.code, 40)
        XCTAssertEqual(error.message, "Wrong username or password")
    }
}
