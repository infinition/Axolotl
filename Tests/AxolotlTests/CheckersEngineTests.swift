import AxolotlKit
import AxolotlModules
import XCTest

final class CheckersEngineTests: XCTestCase {
    func testInitialBoardHas12PiecesPerSideAndLegalMoves() {
        let engine = CheckersEngine()
        let lightCount = engine.board.flatMap { $0 }.filter { $0?.color == .light }.count
        let darkCount = engine.board.flatMap { $0 }.filter { $0?.color == .dark }.count

        XCTAssertEqual(lightCount, 12)
        XCTAssertEqual(darkCount, 12)
        XCTAssertEqual(engine.currentTurn, .light)
        XCTAssertEqual(engine.legalMoves().count, 7)
    }

    func testMandatoryCaptureAndMultiJump() {
        var grid = Array(repeating: Array<CheckersPiece?>(repeating: nil, count: 8), count: 8)
        grid[5][2] = CheckersPiece(color: .light)
        grid[4][3] = CheckersPiece(color: .dark)
        grid[2][5] = CheckersPiece(color: .dark)
        grid[5][6] = CheckersPiece(color: .light) // Quiet mover that must be blocked by mandatory capture

        var engine = CheckersEngine(board: grid, currentTurn: .light)
        let moves = engine.legalMoves()

        XCTAssertEqual(moves.count, 1)
        XCTAssertTrue(moves[0].isCapture)
        XCTAssertEqual(moves[0].to, CheckersCoord(row: 3, col: 4))

        XCTAssertTrue(engine.apply(moves[0]))
        // Must stay on light's turn locked to (3,4) for second capture
        XCTAssertEqual(engine.currentTurn, .light)
        XCTAssertEqual(engine.forcedJumpFrom, CheckersCoord(row: 3, col: 4))

        let secondMoves = engine.legalMoves()
        XCTAssertEqual(secondMoves.count, 1)
        XCTAssertEqual(secondMoves[0].to, CheckersCoord(row: 1, col: 6))

        XCTAssertTrue(engine.apply(secondMoves[0]))
        XCTAssertEqual(engine.capturedByLight, 2)
        XCTAssertEqual(engine.winner, .light)
    }

    func testKingPromotionAndAIProducesValidMove() {
        var grid = Array(repeating: Array<CheckersPiece?>(repeating: nil, count: 8), count: 8)
        grid[1][2] = CheckersPiece(color: .light)
        grid[2][5] = CheckersPiece(color: .dark)

        var engine = CheckersEngine(board: grid, currentTurn: .light)
        let promo = CheckersMove(from: CheckersCoord(row: 1, col: 2), to: CheckersCoord(row: 0, col: 1))
        XCTAssertTrue(engine.apply(promo))
        XCTAssertEqual(engine.piece(at: CheckersCoord(row: 0, col: 1))?.isKing, true)

        let aiMove = CheckersAI.bestMove(in: engine, depth: 3)
        XCTAssertNotNil(aiMove)
        if let aiMove {
            XCTAssertTrue(engine.legalMoves().contains(aiMove))
        }
    }

    func testTurnEnvelopeRoundTrip() throws {
        let move = CheckersMove(from: CheckersCoord(row: 5, col: 0), to: CheckersCoord(row: 4, col: 1))
        let envelope = try move.toTurnEnvelope(matchID: UUID(), senderID: "mac-a", sequence: 1)
        let decoded = try CheckersMove.fromTurnEnvelope(envelope)
        XCTAssertEqual(decoded, move)
    }
}
