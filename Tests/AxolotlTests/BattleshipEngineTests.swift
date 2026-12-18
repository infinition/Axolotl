import AxolotlKit
import AxolotlModules
import XCTest

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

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

    func testFleetIncludesSubmarineWithExpectedLengths() {
        let fleet = BattleshipEngine.generateRandomFleet()
        let lengths = Dictionary(uniqueKeysWithValues: fleet.map { ($0.id, $0.length) })
        XCTAssertEqual(lengths["carrier"], 4)
        XCTAssertEqual(lengths["cruiser"], 3)
        XCTAssertEqual(lengths["destroyer"], 3)
        XCTAssertEqual(lengths["submarine"], 2)
        XCTAssertEqual(lengths["patrol"], 2)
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

    func testEnemyShotIsTrackedWithOutcomeAndNotation() {
        var engine = BattleshipEngine()
        engine.playerShips = [
            NavalShip(id: "submarine", length: 2, origin: GridCoord(row: 2, col: 3), orientation: .horizontal)
        ]
        engine.startBattle()
        engine.isPlayerTurn = false
        guard let (coord, outcome) = engine.fireAIShot() else {
            XCTFail("AI should fire")
            return
        }
        XCTAssertEqual(engine.lastEnemyShotCoord, coord)
        XCTAssertEqual(engine.lastEnemyOutcome, outcome)
        XCTAssertEqual(engine.enemyShots, [coord])
        XCTAssertEqual(GridCoord(row: 2, col: 3).notation, "D3")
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

    func testAIExtendsAlignedHitsAlongShipAxis() {
        let horizontalHits = [GridCoord(row: 3, col: 3), GridCoord(row: 3, col: 4)]
        let horizontalKnowledge = BattleshipAI.Knowledge(
            firedShots: Set(horizontalHits),
            unsunkHits: horizontalHits
        )
        let horizontalEnds = BattleshipAI.prioritizedCandidates(for: horizontalKnowledge).first ?? []
        XCTAssertEqual(
            Set(horizontalEnds),
            Set([GridCoord(row: 3, col: 2), GridCoord(row: 3, col: 5)])
        )

        let verticalHits = [GridCoord(row: 2, col: 6), GridCoord(row: 3, col: 6)]
        let verticalKnowledge = BattleshipAI.Knowledge(
            firedShots: Set(verticalHits),
            unsunkHits: verticalHits
        )
        let verticalEnds = BattleshipAI.prioritizedCandidates(for: verticalKnowledge).first ?? []
        XCTAssertEqual(
            Set(verticalEnds),
            Set([GridCoord(row: 1, col: 6), GridCoord(row: 4, col: 6)])
        )
    }

    func testAIAlwaysPicksAvailableCellsInBounds() {
        let fired: Set<GridCoord> = [
            GridCoord(row: 0, col: 0),
            GridCoord(row: 0, col: 1),
            GridCoord(row: 1, col: 0)
        ]
        let hits = [GridCoord(row: 0, col: 0), GridCoord(row: 0, col: 1)]
        let knowledge = BattleshipAI.Knowledge(firedShots: fired, unsunkHits: hits)
        for seed in 0..<64 {
            var generator = SeededGenerator(state: UInt64(seed))
            guard let pick = BattleshipAI.chooseShot(knowledge: knowledge, using: &generator) else {
                XCTFail("AI should find a candidate")
                return
            }
            XCTAssertTrue(BattleshipEngine.isValidCoord(pick))
            XCTAssertFalse(fired.contains(pick))
        }
    }

    func testAIDoesNotDependOnPlayerFleetLayout() {
        var first = BattleshipEngine()
        var second = BattleshipEngine()
        first.startBattle()
        second.startBattle()
        let fired: Set<GridCoord> = [GridCoord(row: 2, col: 2), GridCoord(row: 2, col: 3)]
        first.enemyShots = fired
        first.aiUnsunkHits = [GridCoord(row: 2, col: 2)]
        second.enemyShots = fired
        second.aiUnsunkHits = [GridCoord(row: 2, col: 2)]
        first.playerShips = []
        second.playerShips = BattleshipEngine.generateRandomFleet()
        for seed in 0..<32 {
            var generatorA = SeededGenerator(state: UInt64(seed))
            var generatorB = SeededGenerator(state: UInt64(seed))
            let pickA = BattleshipAI.chooseShot(in: first, using: &generatorA)
            let pickB = BattleshipAI.chooseShot(in: second, using: &generatorB)
            XCTAssertNotNil(pickA)
            XCTAssertEqual(pickA, pickB, "AI choices must only depend on fired shots and unresolved hits")
        }
    }

    func testAIWinsFullGamesWithUniqueLegalShots() {
        for _ in 0..<8 {
            var engine = BattleshipEngine()
            engine.playerShips = BattleshipEngine.generateRandomFleet()
            engine.startBattle()
            var fired = Set<GridCoord>()
            var shotCount = 0
            while engine.phase == .playing && shotCount < 64 {
                engine.isPlayerTurn = false
                guard let (coord, _) = engine.fireAIShot() else {
                    XCTFail("AI returned no shot while game was running")
                    break
                }
                XCTAssertTrue(BattleshipEngine.isValidCoord(coord))
                XCTAssertTrue(fired.insert(coord).inserted, "AI fired twice at \(coord.notation)")
                shotCount += 1
            }
            XCTAssertEqual(engine.phase, .aiWon)
            XCTAssertLessThanOrEqual(shotCount, 64)
            XCTAssertEqual(engine.enemyShots.count, shotCount)
        }
    }

    func testEngineDecodesSaveWithoutEnemyShotTrackingFields() throws {
        var engine = BattleshipEngine()
        engine.startBattle()
        let encoded = try JSONEncoder().encode(engine)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "lastEnemyShotCoord")
        object.removeValue(forKey: "lastEnemyOutcome")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(BattleshipEngine.self, from: legacyData)
        XCTAssertNil(decoded.lastEnemyShotCoord)
        XCTAssertNil(decoded.lastEnemyOutcome)
        XCTAssertEqual(decoded.phase, .playing)
        XCTAssertEqual(decoded.playerShips.count, 5)
    }

    func testLegacyPreferencesDefaultGameSoundsToEnabled() throws {
        let json = """
        {"language":"en","theme":"liquidGlass","enableHalo":false,"enableLiquidElasticity":true,"openOnHover":false,"enabledCategories":["arcade","shelf"]}
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(AxolotlPreferences.self, from: data)
        XCTAssertTrue(decoded.gameSoundsEnabled)
        XCTAssertEqual(decoded.language, .en)
        XCTAssertEqual(decoded.theme, .liquidGlass)
        XCTAssertFalse(decoded.enableHalo)
        XCTAssertFalse(decoded.openOnHover)
        XCTAssertEqual(decoded.enabledCategories, [.arcade, .shelf])
    }

    func testTurnEnvelopeRoundTrip() throws {
        let payload = BattleshipTurnPayload(coord: GridCoord(row: 2, col: 4), outcome: .hit)
        let envelope = try payload.toTurnEnvelope(matchID: UUID(), senderID: "mac-a", sequence: 3)
        let decoded = try BattleshipTurnPayload.fromTurnEnvelope(envelope)
        XCTAssertEqual(decoded, payload)
    }
}
