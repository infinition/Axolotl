import XCTest
@testable import AxolotlModules

final class DesktopGameTests: XCTestCase {
    func testReefGravityChainsAndEdgeWrapping() {
        var reef = Reef()
        for x in 0..<4 {
            reef.cells[96+x] = 1
            reef.cells[(10 - x)*8+x] = 2
        }
        reef.resolve()
        XCTAssertTrue(reef.cells.allSatisfy { $0 == 0 })
        XCTAssertEqual(reef.score, 80)
        reef.cells[95] = 3
        reef.cells[96] = 3
        reef.cells[97] = 3
        reef.cells[98] = 3
        reef.resolve()
        XCTAssertEqual(reef.score, 80)
        reef.fall(drop: true)
        XCTAssertTrue(reef.fits)
    }

    func testBeatsPredictNextPulseAndConsumeOnce() {
        var track = BeatTracker()
        track.add(0.7, at: 0)
        track.add(0.01, at: 0.1)
        XCTAssertEqual(track.markers, [0.5])
        track.strike(at: 0.51)
        track.strike(at: 0.53)
        XCTAssertEqual(track.hits, 100)
        track.add(0.7, at: 0.5)
        track.add(0.01, at: 1.2)
        XCTAssertTrue(track.markers.isEmpty)
    }

    func testGolfStopsAndHoleIsReachable() {
        var wins = Set<Int>()
        for course in 0..<3 {
            for dx in stride(from: 45, through: 115, by: 2) {
                var game = ShoreGolf(course: course)
                game.shoot(CGSize(width: -dx, height: 66))
                for _ in 0..<1500 where game.moving { game.advance(1 / 120) }
                if game.won { wins.insert(course); break }
            }
        }
        XCTAssertEqual(wins.count, 3)
    }

    func testArcadeCatalogIDs() {
        XCTAssertEqual(Set(ArcadeCatalog.games.map(\.id)).count, 11)
    }
}
