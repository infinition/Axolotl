import XCTest
import AxolotlModules

final class PlaybackTests: XCTestCase {
    func testSafariGPUAndLateArtwork() throws {
        let line = #"{"type":"data","payload":{"title":"Track","parentApplicationBundleIdentifier":"com.apple.Safari","bundleIdentifier":"com.apple.WebKit.GPU","playing":true,"elapsedTime":5,"timestamp":"1970-01-01T00:00:00Z","playbackRate":1.5,"artworkData":"AQI="}}"#
        let track = try XCTUnwrap(NowPlaying.parse(Data(line.utf8)))
        XCTAssertEqual(track.owner, "com.apple.Safari")
        XCTAssertEqual(track.position(at: Date(timeIntervalSince1970: 10)), 20)
        XCTAssertEqual(track.artworkData, Data([1, 2]))
        XCTAssertNil(NowPlaying.parse(Data(#"{"type":"data","payload":{}}"#.utf8)))
    }
}
