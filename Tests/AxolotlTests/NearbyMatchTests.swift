import Network
import XCTest
@testable import AxolotlModules

@MainActor
final class NearbyMatchTests: XCTestCase {
    private func waitFor(_ predicate: () -> Bool) async throws {
        for _ in 0..<120 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(40))
        }
        throw NetworkTestError.timeout
    }
    private enum NetworkTestError: Error { case timeout }

    private func connect(_ game: String) async throws -> (NearbyMatch, NearbyMatch) {
        let a = NearbyMatch(), b = NearbyMatch()
        a.create(game, loopback: true)
        try await waitFor { (a.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(a.port)
        b.join(game, code: a.code, endpoint: .hostPort(host: .ipv4(.loopback), port: port))
        try await waitFor { (a.status == .connected && b.status == .connected) || b.status == .failed }
        XCTAssertEqual(a.status, .connected)
        XCTAssertEqual(b.status, .connected)
        return (a, b)
    }

    func testMalformedTurnsAndRepeatedReadyAreRejected() async {
        let session = BattleshipSession(host: false, send: { _ in })
        session.startBattle()
        XCTAssertTrue(session.accept(.ready))
        XCTAssertFalse(session.accept(.ready))
        XCTAssertFalse(session.accept(.shot(GridCoord(row: -1, col: 6))))
        XCTAssertFalse(session.accept(.shot(GridCoord(row: Int.max, col: 0))))
        let coord = GridCoord(row: 0, col: 0)
        XCTAssertTrue(session.accept(.shot(coord)))
        XCTAssertFalse(session.accept(.shot(coord)))
        session.fireAtEnemy(coord, soundEnabled: false) { _ in }
        XCTAssertFalse(session.accept(.reply(BattleshipTurnPayload(coord: coord, outcome: .sunk("patrol")), nil)))
        XCTAssertTrue(session.accept(.reply(BattleshipTurnPayload(coord: coord, outcome: .miss), nil)))
        XCTAssertFalse(session.accept(.reply(BattleshipTurnPayload(coord: coord, outcome: .miss), nil)))
    }

    func testDraughtsOverLoopback() async throws {
        let (a, b) = try await connect("checkers")
        defer { a.leave(); b.leave() }
        let light = try XCTUnwrap(a.checkers), dark = try XCTUnwrap(b.checkers)
        let move = try XCTUnwrap(light.engine.legalMoves().first)
        dark.tapSquare(move.from) { _ in }
        XCTAssertNil(dark.selectedCoord)
        light.tapSquare(move.from) { _ in }
        light.tapSquare(move.to) { _ in }
        try await waitFor { dark.engine.moveCount == 1 }
        XCTAssertEqual(light.engine, dark.engine)
        XCTAssertFalse(dark.accept(.move(move)))
        let reply = try XCTUnwrap(dark.engine.legalMoves().first)
        dark.tapSquare(reply.from) { _ in }
        dark.tapSquare(reply.to) { _ in }
        try await waitFor { light.engine.moveCount == 2 }
        XCTAssertEqual(light.engine, dark.engine)
        b.leave()
        try await waitFor { a.status == .failed }
    }

    func testNavalGameOverLoopback() async throws {
        let (a, b) = try await connect("battleship")
        defer { a.leave(); b.leave() }
        let host = try XCTUnwrap(a.battle), guest = try XCTUnwrap(b.battle)
        XCTAssertTrue(host.engine.enemyShips.isEmpty)
        host.startBattle()
        XCTAssertFalse(host.engine.isPlayerTurn)
        guest.startBattle()
        try await waitFor { host.engine.isPlayerTurn }
        let misses = (0..<64).map { GridCoord(row: $0 / 8, col: $0 % 8) }.filter { host.engine.playerShip(at: $0) == nil }
        var index = 0
        for ship in guest.engine.playerShips {
            for target in ship.cells {
                host.fireAtEnemy(target, soundEnabled: false) { _ in }
                try await waitFor { host.engine.playerShots.contains(target) }
                XCTAssertTrue(host.engine.playerHitsOnEnemy.contains(target))
                XCTAssertEqual(host.engine.enemyShips.contains(ship), ship.cells.last == target)
                if host.engine.phase == .playing {
                    guest.fireAtEnemy(misses[index], soundEnabled: false) { _ in }
                    index += 1
                    try await waitFor { host.engine.isPlayerTurn && guest.engine.playerShots.count == index }
                }
            }
        }
        XCTAssertEqual(host.engine.phase, .playerWon)
        XCTAssertEqual(guest.engine.phase, .aiWon)
        XCTAssertEqual(host.engine.enemyShipsRemaining, 0)
    }
}
