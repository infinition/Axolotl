import AxolotlModules
import XCTest

final class HangmanEngineTests: XCTestCase {
    func testWinningWordFlow() {
        var engine = HangmanEngine(entry: HangmanWordEntry(word: "ORBIT", categoryKey: "hangman_cat_space"))
        XCTAssertEqual(engine.status, .playing)

        XCTAssertTrue(engine.guess("o"))
        XCTAssertTrue(engine.guess("r"))
        XCTAssertTrue(engine.guess("b"))
        XCTAssertTrue(engine.guess("i"))
        XCTAssertTrue(engine.guess("t"))

        XCTAssertEqual(engine.status, .won)
        XCTAssertEqual(engine.mistakes, 0)
    }

    func testLosingWordFlowAndDuplicateGuesses() {
        var engine = HangmanEngine(entry: HangmanWordEntry(word: "AXE", categoryKey: "hangman_cat_nature"))
        XCTAssertFalse(engine.guess("z"))
        XCTAssertEqual(engine.mistakes, 1)

        // Duplicate letter should not penalize again
        XCTAssertFalse(engine.guess("z"))
        XCTAssertEqual(engine.mistakes, 1)

        for wrong in ["b", "c", "d", "f", "g"] as [Character] {
            XCTAssertFalse(engine.guess(wrong))
        }
        XCTAssertEqual(engine.mistakes, HangmanEngine.maxMistakes)
        XCTAssertEqual(engine.status, .lost)
        XCTAssertEqual(engine.attemptsRemaining, 0)
    }

    func testBilingualWordBanksArePopulated() {
        XCTAssertGreaterThanOrEqual(HangmanEngine.frenchWords.count, 20)
        XCTAssertGreaterThanOrEqual(HangmanEngine.englishWords.count, 20)
    }
}
