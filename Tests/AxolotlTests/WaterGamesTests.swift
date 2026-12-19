@testable import AxolotlModules
import XCTest

final class WaterGamesTests: XCTestCase {
    func testPairsMergeOnlyOnceAndRespectDirection() {
        var p = Pearls()
        p.cells = [2,2,2,2, 2,0,2,4, 4,0,0,0, 0,0,0,0]
        XCTAssertTrue(p.slide(.left))
        XCTAssertEqual(p.cells, [4,4,0,0, 4,4,0,0, 4,0,0,0, 0,0,0,0])
        XCTAssertEqual(p.score, 12)
        p.slide(.down)
        XCTAssertEqual(p.cells, [0,0,0,0, 0,0,0,0, 4,0,0,0, 8,8,0,0])
        XCTAssertTrue(p.slide(.right))
        XCTAssertEqual(p.cells.last, 16)
    }

    func testBlockedBoardAndGoal() {
        var p = Pearls(cells: [2,4,2,4, 4,2,4,2, 2,4,2,4, 4,2,4,2])
        XCTAssertTrue(p.finished)
        p.cells[0] = 1024
        p.cells[4] = 1024
        XCTAssertFalse(p.finished)
        p.slide(.up)
        XCTAssertEqual(p.cells[0], 2048)
    }

    func testDiveCollectsOnceAndStopsAtCollision() {
        var world = Cenote()
        world.gates[0].x = 117
        world.step(0.02)
        world.step(0.02)
        XCTAssertEqual(world.score, 1)
        world.swim()
        world.step(0.02)
        XCTAssertLessThan(world.velocity, 0)
        world.y = 25
        world.step(0.02)
        XCTAssertTrue(world.lost)
        let end = world.distance
        world.step(1)
        XCTAssertEqual(world.distance, end)
    }
}
