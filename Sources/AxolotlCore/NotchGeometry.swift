import AppKit
import CoreGraphics

public enum NotchExpansionState: String, Equatable, Sendable {
    case collapsed
    case peeking
    case expanded
}

public struct NotchScreenMetrics: Equatable, Sendable {
    public let screenFrame: CGRect
    public let hasHardwareNotch: Bool
    public let closedWidth: CGFloat
    public let closedHeight: CGFloat
    public let topInset: CGFloat

    public init(
        screenFrame: CGRect,
        hasHardwareNotch: Bool,
        closedWidth: CGFloat,
        closedHeight: CGFloat,
        topInset: CGFloat
    ) {
        self.screenFrame = screenFrame
        self.hasHardwareNotch = hasHardwareNotch
        self.closedWidth = closedWidth
        self.closedHeight = closedHeight
        self.topInset = topInset
    }

    public static func detect(for screen: NSScreen? = nil) -> NotchScreenMetrics {
        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let targetScreen else {
            return NotchScreenMetrics(
                screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                hasHardwareNotch: false,
                closedWidth: 184,
                closedHeight: 30,
                topInset: 0
            )
        }
        return compute(
            screenFrame: targetScreen.frame,
            safeAreaTop: targetScreen.safeAreaInsets.top,
            auxLeft: targetScreen.auxiliaryTopLeftArea,
            auxRight: targetScreen.auxiliaryTopRightArea,
            menuBarHeight: targetScreen.frame.maxY - targetScreen.visibleFrame.maxY
        )
    }

    public static func compute(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxLeft: CGRect?,
        auxRight: CGRect?,
        menuBarHeight: CGFloat = 0
    ) -> NotchScreenMetrics {
        let hasNotch = safeAreaTop > 0
        if hasNotch {
            let detectedWidth: CGFloat
            if let auxLeft, let auxRight, auxLeft.width > 0, auxRight.width > 0 {
                let gap = screenFrame.width - auxLeft.width - auxRight.width
                detectedWidth = min(max(gap, 168), 260)
            } else {
                detectedWidth = 204
            }
            return NotchScreenMetrics(
                screenFrame: screenFrame,
                hasHardwareNotch: true,
                closedWidth: detectedWidth,
                closedHeight: max(32, safeAreaTop),
                topInset: 0
            )
        } else {
            return NotchScreenMetrics(
                screenFrame: screenFrame,
                hasHardwareNotch: false,
                closedWidth: 184,
                closedHeight: menuBarHeight > 0 ? min(30, menuBarHeight) : 30,
                topInset: 0
            )
        }
    }

    public func fittedSize(_ design: CGSize) -> CGSize {
        guard design.width > 0, design.height > 0 else { return .zero }
        let width = max(1, screenFrame.width - 12)
        let height = max(1, screenFrame.height - 28 - topInset)
        let factor = min(1, width / design.width, height / design.height)
        return CGSize(width: design.width * factor, height: design.height * factor)
    }

    public func collapsedNotchRect() -> CGRect {
        let bottomY = screenFrame.maxY - topInset
        return CGRect(
            x: (screenFrame.midX - closedWidth / 2).rounded(),
            y: bottomY - closedHeight,
            width: closedWidth,
            height: closedHeight
        )
    }

    public func hoverTriggerRect() -> CGRect {
        let notch = collapsedNotchRect()
        let toleranceX: CGFloat = hasHardwareNotch ? 6 : 10
        let toleranceBelow: CGFloat = hasHardwareNotch ? 4 : 8
        return CGRect(
            x: notch.minX - toleranceX,
            y: notch.minY - toleranceBelow,
            width: notch.width + toleranceX * 2,
            height: notch.height + toleranceBelow
        )
    }

    public func approachRect() -> CGRect {
        let notch = collapsedNotchRect()
        let marginX: CGFloat = 18
        let marginBelow: CGFloat = 8
        return CGRect(
            x: notch.minX - marginX,
            y: notch.minY - marginBelow,
            width: notch.width + marginX * 2,
            height: notch.height + marginBelow
        )
    }

    public func panelFrame(for contentSize: CGSize, haloPadding: CGFloat = 28) -> CGRect {
        let width = min(screenFrame.width - 24, contentSize.width + haloPadding * 2)
        let height = min(screenFrame.height - 40, contentSize.height + haloPadding + topInset)
        let x = screenFrame.midX - width / 2
        let y = screenFrame.maxY - height
        return CGRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
    }
}

public enum ReaderGeometry {
    public static func maximized(visible: CGRect, notchBottom: CGFloat, pageAspect: CGFloat,
                                 spread: Bool, center: CGFloat, minimumWidth: CGFloat) -> CGRect {
        let height = max(1, min(visible.maxY, notchBottom) - visible.minY)
        let pagesWidth = (height - 104) * max(0.1, pageAspect) * (spread ? 2 : 1)
        let width = min(visible.width, max(minimumWidth, ceil(pagesWidth) + 32))
        let x = min(max(center - width / 2, visible.minX), visible.maxX - width)
        return CGRect(x: x, y: visible.minY, width: width, height: height)
    }
}
