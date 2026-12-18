import AxolotlModules
import XCTest

final class LyricsTests: XCTestCase {
    func testMultipleTimestampsOffsetsAndRests() {
        let lyrics = Lyrics("[ar:Artist]\r\n[00:02.30][01:00]B\n[00:01.100]A\n[00:08.5]\n[offset:100]")
        XCTAssertEqual(lyrics.cues.map(\.text), ["A", "B", "", "B"])
        XCTAssertNil(lyrics.index(at: 0.9))
        XCTAssertEqual(lyrics.index(at: 1), 0)
        XCTAssertEqual(lyrics.index(at: 2.21), 1)
        XCTAssertEqual(lyrics.index(at: 25), 2)
        XCTAssertEqual(lyrics.index(at: 60), 3)
    }

    func testMalformedAndPlainTextAreNotTimed() {
        let text = "[00:nan]A\n[00:99]B\nLyrics"
        let lyrics = Lyrics(text)
        XCTAssertTrue(lyrics.cues.isEmpty)
        XCTAssertEqual(lyrics.plain, text)
        XCTAssertNil(lyrics.index(at: 10))
    }
}
