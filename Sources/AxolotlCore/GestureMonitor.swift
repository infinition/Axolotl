import AppKit

public enum NotchSwipeDirection: Sendable {
    case left
    case right
    case up
    case down
}

@MainActor
public final class NotchGestureMonitor {
    private var localScrollMonitor: Any?
    private var localKeyMonitor: Any?
    private var accumulatedX: CGFloat = 0
    private var accumulatedY: CGFloat = 0
    private var gestureHandled = false

    public var onSwipe: ((NotchSwipeDirection) -> Void)?
    public var onSwipeDragDelta: ((CGFloat) -> Void)?
    public var onEscape: (() -> Void)?
    public var isPanelUnderCursor: (() -> Bool)?

    public init() {}

    public func start() {
        stop()
        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event)
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onEscape?()
                return nil
            }
            return event
        }
    }

    public func stop() {
        if let localScrollMonitor {
            NSEvent.removeMonitor(localScrollMonitor)
            self.localScrollMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func handleScroll(_ event: NSEvent) {
        guard event.hasPreciseScrollingDeltas else { return }
        guard isPanelUnderCursor?() ?? true else { return }

        if event.phase == .began || event.phase == .mayBegin {
            accumulatedX = 0
            accumulatedY = 0
            gestureHandled = false
        }

        if event.momentumPhase != [] {
            return
        }

        accumulatedX += event.scrollingDeltaX
        accumulatedY += event.scrollingDeltaY

        if !gestureHandled {
            let clamped = min(max(accumulatedX * 0.16, -12), 12)
            onSwipeDragDelta?(clamped)
        }

        let horizontalThreshold: CGFloat = 46
        let verticalThreshold: CGFloat = 52

        if !gestureHandled {
            if abs(accumulatedX) > horizontalThreshold && abs(accumulatedX) > abs(accumulatedY) * 1.35 {
                gestureHandled = true
                let direction: NotchSwipeDirection = accumulatedX < 0 ? .left : .right
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                onSwipeDragDelta?(0)
                onSwipe?(direction)
            } else if abs(accumulatedY) > verticalThreshold && abs(accumulatedY) > abs(accumulatedX) * 1.35 {
                gestureHandled = true
                let direction: NotchSwipeDirection = accumulatedY > 0 ? .down : .up
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                onSwipeDragDelta?(0)
                onSwipe?(direction)
            }
        }

        if event.phase == .ended || event.phase == .cancelled {
            accumulatedX = 0
            accumulatedY = 0
            gestureHandled = false
            onSwipeDragDelta?(0)
        }
    }

    deinit {
        if let localScrollMonitor {
            NSEvent.removeMonitor(localScrollMonitor)
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
        }
    }
}
