import XCTest

@MainActor
final class DrawerModelTests: XCTestCase {
    private let artist = DrawerRoute.artist(Artist(id: "artist-1", name: "Example Artist", albumCount: 1,
                                                   coverArtId: nil, albums: []))
    private let album = DrawerRoute.album(Album(id: "album-1", name: "Example Album", artist: "Example Artist",
                                                artistId: "artist-1", coverArtId: nil, songCount: 0,
                                                duration: 0, year: nil, genre: nil, isStarred: false, songs: []))
    private let genre = DrawerRoute.genre("Ambient")
    private let playlist = DrawerRoute.playlist("playlist-1")

    func testStartsClosed() {
        let drawer = DrawerModel()

        XCTAssertFalse(drawer.isOpen)
        XCTAssertFalse(drawer.canGoBack)
        XCTAssertEqual(drawer.stack, [])
        XCTAssertNil(drawer.top)
        XCTAssertNil(drawer.root)
        XCTAssertNil(drawer.lastOpened)
    }

    func testOpenShowsOneRouteAndRemembersIt() {
        let drawer = DrawerModel()
        drawer.open(artist)

        XCTAssertTrue(drawer.isOpen)
        XCTAssertFalse(drawer.canGoBack)
        XCTAssertEqual(drawer.stack, [artist])
        XCTAssertEqual(drawer.lastOpened, artist)
    }

    func testOpenReplacesTheWholeStack() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.push(album)
        drawer.open(genre)

        XCTAssertEqual(drawer.stack, [genre])
        XCTAssertEqual(drawer.lastOpened, genre)
    }

    func testPushAddsOnTopAndKeepsTheRootAndOpener() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.push(album)

        XCTAssertEqual(drawer.stack, [artist, album])
        XCTAssertEqual(drawer.top, album)
        XCTAssertEqual(drawer.root, artist)
        XCTAssertEqual(drawer.lastOpened, artist)
        XCTAssertTrue(drawer.canGoBack)
    }

    func testPushWhenClosedOpens() {
        let drawer = DrawerModel()
        drawer.push(album)

        XCTAssertEqual(drawer.stack, [album])
        XCTAssertEqual(drawer.lastOpened, album)
    }

    func testPushingTheTopRouteAgainDoesNothing() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.push(album)
        drawer.push(album)

        XCTAssertEqual(drawer.stack, [artist, album])
    }

    func testPushingARouteFurtherDownAddsItAgain() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.push(album)
        drawer.push(artist)

        XCTAssertEqual(drawer.stack, [artist, album, artist])
    }

    func testBackReturnsOneStepThenCloses() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.push(album)
        drawer.push(genre)

        drawer.back()
        XCTAssertEqual(drawer.stack, [artist, album])
        drawer.back()
        XCTAssertEqual(drawer.stack, [artist])
        drawer.back()
        XCTAssertFalse(drawer.isOpen)
        XCTAssertEqual(drawer.lastOpened, artist, "kept so focus can return to the opener")
    }

    func testBackWhenClosedDoesNothing() {
        let drawer = DrawerModel()
        drawer.back()

        XCTAssertFalse(drawer.isOpen)
        XCTAssertNil(drawer.lastOpened)
    }

    func testCloseEmptiesTheStackAndKeepsTheOpener() {
        let drawer = DrawerModel()
        drawer.open(playlist)
        drawer.push(album)
        drawer.close()

        XCTAssertFalse(drawer.isOpen)
        XCTAssertEqual(drawer.stack, [])
        XCTAssertEqual(drawer.lastOpened, playlist)
    }

    func testShowFromTheCollectionOpens() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.show(album, fromDrawer: false)

        XCTAssertEqual(drawer.stack, [album])
        XCTAssertEqual(drawer.lastOpened, album)
    }

    func testShowFromInsideTheDrawerPushes() {
        let drawer = DrawerModel()
        drawer.open(artist)
        drawer.show(album, fromDrawer: true)

        XCTAssertEqual(drawer.stack, [artist, album])
        XCTAssertEqual(drawer.lastOpened, artist)
    }
}
