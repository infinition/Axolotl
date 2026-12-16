import AxolotlKit
import AxolotlModules
import XCTest

final class BattleshipEngineTests: XCTestCase {
    func testGeneratedFleetHasNoOverlapsAndExactTotalCells() {
        let fleet = BattleshipEngine.generateRandomFleet()
        XCTAssertEqual(fleet.count, 5)
        let allCells = fleet.flatMap(\.cells)
        XCTAssertEqual(allCells.count, 14)
        XCTAssertEqual(Set(allCells).count, 14)
        for cell in allCells {
            XCTAssertTrue(BattleshipEngine.isValidCoord(cell))
        }
    }

    func testSinkingEnemyShipAndWinningBattle() {
        var engine = BattleshipEngine()
        engine.enemyShips = [
            NavalShip(id: "patrol", length: 2, origin: GridCoord(row: 0, col: 0), orientation: .horizontal)
        ]
        engine.startBattle()

        let miss = engine.firePlayerShot(at: GridCoord(row: 5, col: 5))
        XCTAssertEqual(miss, .miss)
        XCTAssertFalse(engine.isPlayerTurn)

        _ = engine.fireAIShot()
        XCTAssertTrue(engine.isPlayerTurn)

        let hit = engine.firePlayerShot(at: GridCoord(row: 0, col: 0))
        XCTAssertEqual(hit, .hit)

        _ = engine.fireAIShot()

        let sunk = engine.firePlayerShot(at: GridCoord(row: 0, col: 1))
        XCTAssertEqual(sunk, .sunk("patrol"))
        XCTAssertEqual(engine.phase, .playerWon)
    }

    func testAIHuntsAdjacentCellsAfterScoringHit() {
        var engine = BattleshipEngine()
        engine.startBattle()
        engine.isPlayerTurn = false
        let center = GridCoord(row: 3, col: 3)
        engine.enemyShots = [center]
        engine.aiUnsunkHits = [center]

        let pick = BattleshipAI.chooseShot(in: engine)
        XCTAssertNotNil(pick)
        if let pick {
            let manhattan = abs(pick.row - center.row) + abs(pick.col - center.col)
            XCTAssertEqual(manhattan, 1, "Hunt-target AI must probe an orthogonal neighbor after a hit")
        }
    }

    func testTurnEnvelopeRoundTrip() throws {
        let payload = BattleshipTurnPayload(coord: GridCoord(row: 2, col: 4), outcome: .hit)
        let envelope = try payload.toTurnEnvelope(matchID: UUID(), senderID: "mac-a", sequence: 3)
        let decoded = try BattleshipTurnPayload.fromTurnEnvelope(envelope)
        XCTAssertEqual(decoded, payload)
    }
}
