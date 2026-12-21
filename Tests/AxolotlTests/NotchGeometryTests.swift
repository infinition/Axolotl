import AxolotlCore
import CoreGraphics
import XCTest

final class NotchGeometryTests: XCTestCase {
    func testReaderUsesVisibleHeightAndRespectsSecondaryDisplay() {
        let screen = CGRect(x: -1500, y: 62, width: 1400, height: 900)
        let frame = ReaderGeometry.maximized(visible: screen, notchBottom: 914, pageAspect: 0.72,
                                             spread: true, center: -120, minimumWidth: 420)
        XCTAssertEqual(frame.maxY, 914)
        XCTAssertEqual(frame.minY, screen.minY)
        XCTAssertEqual(frame.maxX, screen.maxX)
        let single = ReaderGeometry.maximized(visible: screen, notchBottom: 1100, pageAspect: 0.72,
                                              spread: false, center: -800, minimumWidth: 420)
        XCTAssertEqual(single.height, 900)
        XCTAssertLessThan(single.width, frame.width)
    }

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

    func testNotchlessDisplayAttachesToTop() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            auxLeft: nil,
            auxRight: nil
        )
        XCTAssertFalse(metrics.hasHardwareNotch)
        XCTAssertEqual(metrics.topInset, 0)
        XCTAssertEqual(metrics.closedWidth, 184)
    }

    func testNotchlessDisplayFitsMenuBarOnSecondaryScreen() {
        let metrics = NotchScreenMetrics.compute(
            screenFrame: CGRect(x: -1440, y: 120, width: 1440, height: 900),
            safeAreaTop: 0, auxLeft: nil, auxRight: nil, menuBarHeight: 24
        )
        XCTAssertEqual(metrics.collapsedNotchRect().maxY, 1020)
        XCTAssertEqual(metrics.collapsedNotchRect().minY, 996)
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

    func testPillModeHoverTriggerMatchesTopEdge() {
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
        XCTAssertEqual(notch.maxY, 1440, accuracy: 0.5)

        let hover = metrics.hoverTriggerRect()
        XCTAssertEqual(hover.width, 204, accuracy: 0.5)
        XCTAssertEqual(hover.minY, 1402, accuracy: 0.5)
        XCTAssertEqual(hover.maxY, 1440, accuracy: 0.5)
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
        XCTAssertLessThanOrEqual(size.height, 292)
        XCTAssertEqual(size.width / size.height, 564.0 / 463, accuracy: 0.001)
        XCTAssertEqual(metrics.fittedSize(.zero), .zero)
    }
}
