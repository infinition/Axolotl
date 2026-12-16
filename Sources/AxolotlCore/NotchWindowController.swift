import AppKit
import SwiftUI

public final class KeyableNotchPanel: NSPanel {
    public var allowsKeyFocus: Bool = false

    public override var canBecomeKey: Bool { allowsKeyFocus }
    public override var canBecomeMain: Bool { false }

    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchPassthroughHostingView<Content: View>: NSHostingView<Content> {
    var activeHitSize: CGSize = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        let hitWidth = activeHitSize.width
        let hitHeight = activeHitSize.height
        let originX = (bounds.width - hitWidth) / 2
        let originY = isFlipped ? 0 : (bounds.height - hitHeight)
        let hitRect = CGRect(x: originX, y: originY, width: hitWidth, height: hitHeight)
        guard hitRect.contains(localPoint) else {
            return nil
        }
        return super.hitTest(point)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

public enum PointerNotchZone: Equatable, Sendable {
    case outside
    case approaching
    case insideNotch
}

@MainActor
public final class NotchWindowController {
    public static let canvasSize = CGSize(width: 680, height: 590)

    private var panel: KeyableNotchPanel?
    private var hostingView: NSView?
    private var updateHitSize: ((CGSize) -> Void)?

    private var screenObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalDragMonitor: Any?
    private var globalClickMonitor: Any?
    private var mouseIgnoreWorkItem: DispatchWorkItem?

    private var dragWakeActive = false
    private var currentZone: PointerNotchZone = .outside
    private var activeContentSize: CGSize = .zero
    private var activeState: NotchExpansionState = .collapsed

    public private(set) var metrics: NotchScreenMetrics = NotchScreenMetrics.detect()

    public var onPointerZoneChanged: ((PointerNotchZone) -> Void)?
    public var onExternalDragNearNotch: (() -> Void)?
    public var onOutsideClick: (() -> Void)?
    public var onScreenMetricsChanged: ((NotchScreenMetrics) -> Void)?

    public init() {}

    public func install<Content: View>(rootView: Content) {
        metrics = detectPreferredScreenMetrics()
        activeContentSize = CGSize(width: metrics.closedWidth, height: metrics.closedHeight)
        activeState = .collapsed

        let frame = canvasFrame()
        let panel = KeyableNotchPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = true

        let host = NotchPassthroughHostingView(rootView: rootView)
        host.frame = CGRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        self.hostingView = host
        self.updateHitSize = { [weak host] size in
            host?.activeHitSize = size
        }

        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel

        syncHitRect()
        startObservers()
    }

    public func updateWindowFrame(
        for contentSize: CGSize,
        state: NotchExpansionState,
        requestKeyFocus: Bool
    ) {
        guard let panel else { return }
        mouseIgnoreWorkItem?.cancel()
        activeContentSize = contentSize
        activeState = state
        syncHitRect()

        if state == .collapsed {
            panel.allowsKeyFocus = false
            let work = DispatchWorkItem { [weak self, weak panel] in
                guard let self, let panel, self.activeState == .collapsed else { return }
                panel.ignoresMouseEvents = true
            }
            mouseIgnoreWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        } else {
            panel.ignoresMouseEvents = false
            panel.allowsKeyFocus = true
            if requestKeyFocus {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
    }

    public func isCursorInsidePanel() -> Bool {
        activeNotchScreenRect(extraMargin: 22).contains(NSEvent.mouseLocation)
    }

    public func currentPointerZone() -> PointerNotchZone {
        computePointerZone(for: NSEvent.mouseLocation)
    }

    private func detectPreferredScreenMetrics() -> NotchScreenMetrics {
        let notchedScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
        return NotchScreenMetrics.detect(for: notchedScreen ?? NSScreen.main ?? NSScreen.screens.first)
    }

    private func canvasFrame() -> CGRect {
        let w = min(Self.canvasSize.width, metrics.screenFrame.width)
        let h = min(Self.canvasSize.height, metrics.screenFrame.height - 20)
        return CGRect(
            x: (metrics.screenFrame.midX - w / 2).rounded(),
            y: (metrics.screenFrame.maxY - h).rounded(),
            width: w.rounded(),
            height: h.rounded()
        )
    }

    private func syncHitRect() {
        let hitWidth = activeContentSize.width + 16
        let hitHeight = activeContentSize.height + metrics.topInset + 14
        updateHitSize?(CGSize(width: hitWidth, height: hitHeight))
    }

    private func innerTriggerRect() -> CGRect {
        let width = max(metrics.closedWidth + 64, 260)
        let height = max(metrics.closedHeight + 18, 52)
        return CGRect(
            x: metrics.screenFrame.midX - width / 2,
            y: metrics.screenFrame.maxY - height - metrics.topInset,
            width: width,
            height: height + metrics.topInset
        )
    }

    private func magneticApproachRect() -> CGRect {
        let width = max(metrics.closedWidth + 160, 360)
        let height = max(metrics.closedHeight + 48, 84)
        return CGRect(
            x: metrics.screenFrame.midX - width / 2,
            y: metrics.screenFrame.maxY - height - metrics.topInset,
            width: width,
            height: height + metrics.topInset
        )
    }

    private func activeNotchScreenRect(extraMargin: CGFloat) -> CGRect {
        let width = activeContentSize.width + extraMargin * 2
        let height = activeContentSize.height + extraMargin + metrics.topInset
        return CGRect(
            x: metrics.screenFrame.midX - width / 2,
            y: metrics.screenFrame.maxY - height,
            width: width,
            height: height
        )
    }

    private func computePointerZone(for mouse: NSPoint) -> PointerNotchZone {
        if activeState == .expanded {
            if activeNotchScreenRect(extraMargin: 24).contains(mouse) || innerTriggerRect().contains(mouse) {
                return .insideNotch
            }
            return .outside
        }
        if innerTriggerRect().contains(mouse) {
            return .insideNotch
        }
        if magneticApproachRect().contains(mouse) {
            return .approaching
        }
        return .outside
    }

    private func evaluatePointerLocation() {
        let zone = computePointerZone(for: NSEvent.mouseLocation)
        if zone != currentZone {
            currentZone = zone
            onPointerZoneChanged?(zone)
        }
    }

    private func startObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.metrics = self.detectPreferredScreenMetrics()
                self.panel?.setFrame(self.canvasFrame(), display: true)
                self.syncHitRect()
                self.onScreenMetricsChanged?(self.metrics)
            }
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            Task { @MainActor in
                self?.evaluatePointerLocation()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.evaluatePointerLocation()
            return event
        }

        globalDragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                if event.type == .leftMouseUp {
                    self.dragWakeActive = false
                    return
                }
                let mouse = NSEvent.mouseLocation
                let zoneWidth = max(self.metrics.closedWidth + 180, 380)
                let triggerZone = CGRect(
                    x: self.metrics.screenFrame.midX - zoneWidth / 2,
                    y: self.metrics.screenFrame.maxY - 84,
                    width: zoneWidth,
                    height: 84
                )
                if triggerZone.contains(mouse) && !self.dragWakeActive {
                    let pasteboard = NSPasteboard(name: .drag)
                    if pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
                        self.dragWakeActive = true
                        self.onExternalDragNearNotch?()
                    }
                }
            }
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.activeNotchScreenRect(extraMargin: 12).contains(NSEvent.mouseLocation) {
                    self.onOutsideClick?()
                }
            }
        }
    }

    public func teardown() {
        mouseIgnoreWorkItem?.cancel()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
        if let globalDragMonitor {
            NSEvent.removeMonitor(globalDragMonitor)
        }
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
        }
        panel?.orderOut(nil)
        panel = nil
    }
}
