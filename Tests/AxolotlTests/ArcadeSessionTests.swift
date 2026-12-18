import AxolotlKit
@testable import AxolotlModules
import XCTest

final class ArcadeSessionTests: XCTestCase {
    func testEveryShipHasArt() {
        XCTAssertEqual(Set(FleetAtlas.images.keys), Set(BattleshipEngine.fleetSpec.map(\.id)))
    }

    @MainActor func testResumePendingTurns() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let navalURL = directory.appendingPathComponent("fleet")
        let boardURL = directory.appendingPathComponent("board")
        do {
            let game = BattleshipSession(saveURL: navalURL)
            game.startBattle()
            game.fireAtEnemy(GridCoord(row: 1, col: 2), soundEnabled: false) { _ in }
            let board = CheckersSession(saveURL: boardURL)
            board.selectMode(.casualAI)
            let move = try XCTUnwrap(board.engine.legalMoves().first)
            board.tapSquare(move.from) { _ in }
            board.tapSquare(move.to) { _ in }
        }
        let game = BattleshipSession(saveURL: navalURL)
        let board = CheckersSession(saveURL: boardURL)
        XCTAssertTrue(game.isAIFiring)
        XCTAssertTrue(board.isAIThinking)
        for _ in 0..<100 where game.isAIFiring || board.isAIThinking {
            try await Task.sleep(for: .milliseconds(30))
        }
        XCTAssertEqual(game.engine.enemyShots.count, 1)
        XCTAssertTrue(game.engine.isPlayerTurn)
        XCTAssertEqual(board.engine.currentTurn, .light)
        XCTAssertEqual(board.engine.moveCount, 2)
    }

    @MainActor func testSwitchToLocalCancelsComputerMove() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let board = CheckersSession(saveURL: url)
        let move = try XCTUnwrap(board.engine.legalMoves().first)
        board.tapSquare(move.from) { _ in }
        board.tapSquare(move.to) { _ in }
        board.selectMode(.localTwoPlayer)
        XCTAssertFalse(board.isAIThinking)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(board.engine.moveCount, 1)
    }

    func testSpellingAndHints() {
        for bank in [HangmanEngine.frenchWords, HangmanEngine.englishWords] {
            XCTAssertGreaterThanOrEqual(Set(bank.map(\.word)).count, 60)
            for entry in bank {
                var game = HangmanEngine(entry: entry)
                for _ in 0..<entry.word.count {
                    if let hint = game.hint { game.guess(hint) }
                }
                XCTAssertEqual(game.status, .won)
                XCTAssertEqual(String(game.maskedLetters.compactMap { $0 }), entry.word)
                XCTAssertNil(game.hint)
            }
        }
    }

    @MainActor func testChangingNextSpreadPreservesCurrentCards() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let session = TarotSession(language: .fr, saveURL: url)
        session.selectMode(.five)
        session.updateQuestion("  ?  ")
        session.draw()
        session.reveal(2)
        session.selectMode(.single)
        session.syncLanguage(.en)
        XCTAssertEqual(session.spreadMode, .five)
        XCTAssertEqual(Set(session.cards.map(\.imageID)).count, 5)
        XCTAssertEqual(session.revealedCardIDs, [session.cards[2].id])
        XCTAssertEqual(session.history.count, 1)
        XCTAssertEqual(session.currentQuestion, "?")
    }
}
