import AxolotlCore
import CoreGraphics
import XCTest

final class NotchGeometryTests: XCTestCase {
    func testHardwareNotchComputation() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 37,
            auxLeft: CGRect(x: 0, y: 945, width: 656, height: 37),
            auxRight: CGRect(x: 856, y: 945, width: 656, height: 37)
        )
        XCTAssertTrue(metrics.hasHardwareNotch)
        XCTAssertEqual(metrics.closedWidth, 200)
        XCTAssertEqual(metrics.closedHeight, 37)
        XCTAssertEqual(metrics.topInset, 0)
    }

    func testNotchlessDisplayFallsBackToFloatingPill() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            auxLeft: nil,
            auxRight: nil
        )
        XCTAssertFalse(metrics.hasHardwareNotch)
        XCTAssertEqual(metrics.topInset, 6)
        XCTAssertEqual(metrics.closedWidth, 184)
    }

    func testHoverTriggerHugsTheNotchOnly() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            safeAreaTop: 38,
            auxLeft: CGRect(x: 0, y: 1131, width: 790, height: 38),
            auxRight: CGRect(x: 1010, y: 1131, width: 790, height: 38)
        )
        let notch = metrics.collapsedNotchRect()
        XCTAssertEqual(notch.midX, 900, accuracy: 1)
        XCTAssertEqual(notch.maxY, 1169, accuracy: 0.5)
        XCTAssertEqual(notch.width, 220, accuracy: 0.5)
        XCTAssertEqual(notch.height, 38, accuracy: 0.5)

        let hover = metrics.hoverTriggerRect()
        XCTAssertEqual(hover.maxY, 1169, accuracy: 0.5)
        XCTAssertEqual(hover.width, 232, accuracy: 0.5)
        XCTAssertEqual(hover.minY, 1127, accuracy: 0.5)

        let approach = metrics.approachRect()
        XCTAssertTrue(approach.contains(hover))
        XCTAssertGreaterThanOrEqual(approach.minY, 1123)
    }

    func testPillModeHoverTriggerMatchesFloatingPill() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            auxLeft: nil,
            auxRight: nil
        )
        let notch = metrics.collapsedNotchRect()
        XCTAssertEqual(notch.midX, 1280, accuracy: 1)
        XCTAssertEqual(notch.width, 184, accuracy: 0.5)
        XCTAssertEqual(notch.height, 30, accuracy: 0.5)
        XCTAssertEqual(notch.maxY, 1434, accuracy: 0.5)

        let hover = metrics.hoverTriggerRect()
        XCTAssertEqual(hover.width, 204, accuracy: 0.5)
        XCTAssertEqual(hover.minY, 1396, accuracy: 0.5)
        XCTAssertEqual(hover.maxY, 1434, accuracy: 0.5)
    }

    func testPanelFrameIsCenteredAtTopOfScreen() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            safeAreaTop: 34,
            auxLeft: CGRect(x: 0, y: 866, width: 620, height: 34),
            auxRight: CGRect(x: 820, y: 866, width: 620, height: 34)
        )
        let frame = metrics.panelFrame(for: CGSize(width: 480, height: 240), haloPadding: 30)
        XCTAssertEqual(frame.midX, 720, accuracy: 1)
        XCTAssertEqual(frame.maxY, 900, accuracy: 1)
    }

    func testCompactDisplayPreservesAspectAndClearance() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: -400, y: 0, width: 400, height: 320),
            safeAreaTop: 0, auxLeft: nil, auxRight: nil
        )
        let size = metrics.fittedSize(CGSize(width: 564, height: 463))
        XCTAssertLessThanOrEqual(size.width, 388)
        XCTAssertLessThanOrEqual(size.height, 286)
        XCTAssertEqual(size.width / size.height, 564.0 / 463, accuracy: 0.001)
        XCTAssertEqual(metrics.fittedSize(.zero), .zero)
    }
}
