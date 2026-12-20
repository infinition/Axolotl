import XCTest
@testable import AxolotlModules

final class DesktopGameTests: XCTestCase {
    @MainActor func testCoralsCentersInUsableScreenArea() {
        for area in [CGRect(x: 0, y: 75, width: 1800, height: 1054),
                     CGRect(x: -1440, y: -180, width: 1365, height: 874),
                     CGRect(x: 1920, y: 0, width: 800, height: 550)] {
            let frame = ReefPanel.centeredFrame(in: area)
            XCTAssertEqual(frame.midX, area.midX)
            XCTAssertEqual(frame.midY, area.midY)
            XCTAssertTrue(area.insetBy(dx: 14, dy: 14).contains(frame))
            XCTAssertEqual(frame.width, 360)
            XCTAssertEqual(frame.height, min(620, area.height - 28))
        }
        XCTAssertTrue(ReefGame().pinned)
    }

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

    @MainActor func testReefPauseResumeAndSingleDrop() {
        let game = ReefGame()
        game.input(36)
        XCTAssertTrue(game.playing)
        game.input(123)
        XCTAssertEqual(game.reef.x, 2)
        game.input(126)
        XCTAssertEqual(game.reef.rotation, 1)
        let target = game.reef.landing
        game.input(49)
        game.input(49, repeating: true)
        XCTAssertEqual(game.reef.cells.filter { $0 != 0 }.count, 2)
        XCTAssertTrue(target.allSatisfy { game.reef.cells[$0.1 * Reef.width + $0.0] > 0 })
        game.input(53)
        XCTAssertFalse(game.playing)
        game.input(125)
        XCTAssertEqual(game.reef.y, 0)
        game.input(36)
        game.input(125)
        XCTAssertEqual(game.reef.y, 1)
        game.pause()
    }

    func testReefRotatesAtWallsAndFloor() {
        var reef = Reef()
        XCTAssertTrue(reef.move(0, 0, spin: true))
        while reef.move(-1, 0) {}
        XCTAssertTrue(reef.move(0, 0, spin: true))
        XCTAssertTrue(reef.fits)
        XCTAssertTrue(reef.move(0, 0, spin: true))
        XCTAssertTrue(reef.fits)
        XCTAssertTrue(reef.move(0, 0, spin: true))
        while reef.move(0, 1) {}
        XCTAssertTrue(reef.move(0, 0, spin: true))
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
