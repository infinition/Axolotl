import AxolotlCore
import XCTest

final class WeatherTests: XCTestCase {
    func window(_ id: UInt32, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, height: CGFloat = 200) -> WeatherWindow {
        WeatherWindow(id: id, frame: CGRect(x: x, y: y, width: width, height: height))
    }

    func testOpenLedgeCannotFillOrLeavePermanentWater() {
        var water = WeatherPhysics(width: 750, rain: true)
        water.update([window(7, 45, 80, 650)], interval: 0.25)
        for _ in 0..<480 {
            water.deposit(x: 200, from: 0, to: 150, amount: 0.28)
            water.settle(dt: 1 / 24)
        }
        XCTAssertLessThan(water.columns[40].depth, 0.1)
        XCTAssertTrue(water.takeFragments().allSatisfy { $0.x < 45 || $0.x >= 695 })
    }

    func testRunoffHitsForegroundEvenWhenSkylineBelongsToRearWindow() {
        let back = window(1, 0, 60, 110)
        let front = window(2, 80, 135, 170)
        let shield = RainShield(bounds: CGRect(x: 0, y: 0, width: 300, height: 400),
                                windows: [front.frame, back.frame])
        let start = CGPoint(x: 112, y: 73)
        XCTAssertEqual(shield.contact(from: start, to: CGPoint(x: 112, y: 159)),
                       .top(CGPoint(x: 112, y: 135)))
        XCTAssertEqual(shield.contact(from: CGPoint(x: 112, y: 136), to: CGPoint(x: 123, y: 175)), .blocked)
        XCTAssertEqual(shield.contact(from: CGPoint(x: 255, y: 145), to: CGPoint(x: 245, y: 151)), .blocked)
        XCTAssertEqual(shield.contact(from: CGPoint(x: 255, y: 125), to: CGPoint(x: 245, y: 129)), .clear)
        XCTAssertFalse(shield.exposed.contains { $0.contains(CGPoint(x: 95, y: 160)) })
    }

    func testMaskMatchesUnionAndRestoresExposedAreasOnMove() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 350)
        let back = window(1, 40, 100, 160).frame
        for front in [window(2, 95, 140, 180).frame, window(2, 250, -20, 200).frame] {
            let shield = RainShield(bounds: bounds, windows: [front, back])
            for x in stride(from: 2, to: 400, by: 9) {
                for y in stride(from: 2, to: 350, by: 7) {
                    let p = CGPoint(x: x, y: y)
                    XCTAssertEqual(shield.exposed.contains { $0.contains(p) }, !front.contains(p) && !back.contains(p))
                }
            }
        }
        XCTAssertEqual(RainShield(bounds: bounds, windows: []).exposed, [bounds])
        XCTAssertTrue(RainShield(bounds: bounds, windows: [bounds]).exposed.isEmpty)
    }

    func testRainCannotTunnelThroughThinWindowOrCorner() {
        let shield = RainShield(bounds: CGRect(x: 0, y: 0, width: 300, height: 400),
                                windows: [window(1, 40, 120, 100, height: 12).frame])
        XCTAssertEqual(shield.contact(from: CGPoint(x: 90, y: 100), to: CGPoint(x: 110, y: 180)),
                       .top(CGPoint(x: 95, y: 120)))
        XCTAssertEqual(shield.contact(from: CGPoint(x: 37, y: 119), to: CGPoint(x: 45, y: 139)), .blocked)
        XCTAssertEqual(shield.contact(from: CGPoint(x: 37, y: 119), to: CGPoint(x: 41, y: 150)), .clear)
    }

    func testSnowPilesAndShakeReleasesItUnderGravity() throws {
        var snow = WeatherPhysics(width: 350, rain: false)
        snow.update([window(1, 50, 100, 200)], interval: 0.1)
        for _ in 0..<8 { snow.deposit(x: 125, from: 0, to: 110, amount: 2) }
        snow.settle(dt: 0.04)
        XCTAssertLessThan(snow.columns[25].surface, 98)
        XCTAssertGreaterThan(snow.columns[26].depth, 0)
        snow.update([window(1, 54, 100, 200)], interval: 0.1)
        let gentle = snow.takeFragments().reduce(0) { $0 + $1.amount }
        snow.update([window(1, 0, 100, 200)], interval: 0.05)
        let fragments = snow.takeFragments()
        XCTAssertGreaterThan(fragments.reduce(0) { $0 + $1.amount }, gentle)
        var chip = try XCTUnwrap(fragments.first)
        let initial = chip.vy
        chip.advance(0.04)
        XCTAssertGreaterThan(chip.vy, initial)
        XCTAssertNotEqual(chip.vx, 0)
    }

    func testWaterLevelsAndDrainsWhenBarrierMoves() {
        var water = WeatherPhysics(width: 200, rain: true)
        let floor = window(1, 0, 150, 200), left = window(2, 0, 80, 50), right = window(3, 150, 90, 50)
        water.update([floor, left, right], interval: 0.1)
        water.deposit(x: 110, from: 0, to: 160, amount: 100)
        for _ in 0..<40 { water.settle(dt: 0.04) }
        XCTAssertEqual(water.columns[12].depth, 5, accuracy: 0.05)
        XCTAssertEqual(water.columns[25].depth, 5, accuracy: 0.05)
        XCTAssertTrue(water.takeFragments().isEmpty)
        water.update([floor, left], interval: 0.1)
        for _ in 0..<80 { water.settle(dt: 0.04) }
        XCTAssertGreaterThan(water.takeFragments().reduce(0) { $0 + $1.amount }, 75)
    }

    func testOverlappingWallsMustReachFloorAndOverflowUsesLowerLip() {
        var water = WeatherPhysics(width: 150, rain: true)
        let floor = window(1, 0, 150, 150), left = window(2, 0, 60, 25), right = window(3, 125, 140, 25)
        water.update([floor, left, right], interval: 0.1)
        for _ in 0..<200 {
            water.deposit(x: 70, from: 0, to: 160, amount: 2)
            water.settle(dt: 0.04)
        }
        let overflow = water.takeFragments()
        XCTAssertTrue(overflow.contains { $0.x > 125 })
        XCTAssertFalse(overflow.contains { $0.x < 25 })
        water.update([floor, window(2, 0, 60, 25, height: 40), right], interval: 0.1)
        for _ in 0..<80 { water.settle(dt: 0.04) }
        XCTAssertTrue(water.takeFragments().contains { $0.x < 25 })
    }
}
