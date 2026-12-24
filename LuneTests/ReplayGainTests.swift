import XCTest

final class ReplayGainTests: XCTestCase {
    private func song(_ extra: String) throws -> Song {
        try JSONDecoder().decode(Song.self, from: Data(#"{"id":"1","title":"A"\#(extra)}"#.utf8))
    }

    func testDecoding() throws {
        let tagged = try song(#","replayGain":{"trackGain":-7.5,"albumGain":-6,"trackPeak":0.9,"albumPeak":0.95}"#)
        XCTAssertEqual(tagged.replayGain, ReplayGain(trackGain: -7.5, albumGain: -6, trackPeak: 0.9, albumPeak: 0.95))
        XCTAssertNil(try song("").replayGain)
        XCTAssertEqual(try song(#","replayGain":{}"#).replayGain, ReplayGain())
        XCTAssertNil(try song(#","replayGain":"loud""#).replayGain, "a malformed value must not lose the song")
    }

    func testScale() {
        let gain = ReplayGain(trackGain: -20, albumGain: -6)
        XCTAssertEqual(ReplayGainMode.off.scale(for: gain), 1)
        XCTAssertEqual(ReplayGainMode.track.scale(for: gain), 0.1, accuracy: 0.0001)
        XCTAssertEqual(ReplayGainMode.album.scale(for: gain), 0.5012, accuracy: 0.0001)
        XCTAssertEqual(ReplayGainMode.track.scale(for: ReplayGain(trackGain: 8)), 1, "never boosts")
        XCTAssertEqual(ReplayGainMode.album.scale(for: ReplayGain(trackGain: -20)), 0.1, accuracy: 0.0001)
        XCTAssertEqual(ReplayGainMode.track.scale(for: ReplayGain()), 1)
        XCTAssertEqual(ReplayGainMode.track.scale(for: nil), 1)
    }
}
