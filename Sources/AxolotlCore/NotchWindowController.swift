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

@MainActor
public final class NotchWindowController {
    private var panel: KeyableNotchPanel?
    private var screenObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalDragMonitor: Any?
    private var globalClickMonitor: Any?
    private var shrinkWorkItem: DispatchWorkItem?

    private var dragWakeActive = false
    private var isPointerInActiveZone = false
    private var activeContentSize: CGSize = .zero
    private var activeState: NotchExpansionState = .collapsed

    public private(set) var metrics: NotchScreenMetrics = NotchScreenMetrics.detect()

    public var onPointerPresenceChanged: ((Bool) -> Void)?
    public var onExternalDragNearNotch: (() -> Void)?
    public var onOutsideClick: (() -> Void)?
    public var onScreenMetricsChanged: ((NotchScreenMetrics) -> Void)?

    public init() {}

    public func install<Content: View>(rootView: Content) {
        metrics = NotchScreenMetrics.detect()
        activeContentSize = CGSize(width: metrics.closedWidth, height: metrics.closedHeight)
        activeState = .collapsed
        let frame = metrics.panelFrame(for: activeContentSize, haloPadding: 14)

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
        panel.contentView = NSHostingView(rootView: rootView)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel

        startObservers()
    }

    public func updateWindowFrame(
        for contentSize: CGSize,
        state: NotchExpansionState,
        requestKeyFocus: Bool
    ) {
        guard let panel else { return }
        shrinkWorkItem?.cancel()
        activeContentSize = contentSize
        activeState = state
        panel.allowsKeyFocus = requestKeyFocus

        let haloPad: CGFloat = state == .collapsed ? 14 : 32
        let targetFrame = metrics.panelFrame(for: contentSize, haloPadding: haloPad)

        if state == .collapsed {
            let work = DispatchWorkItem { [weak self, weak panel] in
                guard let self, let panel, self.activeState == .collapsed else { return }
                let collapsedFrame = self.metrics.panelFrame(for: self.activeContentSize, haloPadding: 14)
                panel.setFrame(collapsedFrame, display: true)
            }
            shrinkWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.52, execute: work)
        } else {
            let current = panel.frame
            let unionWidth = max(current.width, targetFrame.width)
            let unionHeight = max(current.height, targetFrame.height)
            let immediateFrame = CGRect(
                x: (metrics.screenFrame.midX - unionWidth / 2).rounded(),
                y: (metrics.screenFrame.maxY - unionHeight).rounded(),
                width: unionWidth.rounded(),
                height: unionHeight.rounded()
            )
            panel.setFrame(immediateFrame, display: true)

            if targetFrame.width < unionWidth || targetFrame.height < unionHeight {
                let work = DispatchWorkItem { [weak self, weak panel] in
                    guard let self, let panel, self.activeState != .collapsed else { return }
                    panel.setFrame(targetFrame, display: true)
                }
                shrinkWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.48, execute: work)
            }

            if requestKeyFocus {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    public func isCursorInsidePanel() -> Bool {
        activeNotchScreenRect(extraMargin: 18).contains(NSEvent.mouseLocation)
    }

    public func isCursorInApproachZone() -> Bool {
        approachZoneRect().contains(NSEvent.mouseLocation)
    }

    private func approachZoneRect() -> CGRect {
        let width = max(metrics.closedWidth + 88, 280)
        let height = max(metrics.closedHeight + 16, 48)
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

    private func evaluatePointerLocation() {
        let mouse = NSEvent.mouseLocation
        let inside: Bool
        if activeState == .collapsed {
            inside = approachZoneRect().contains(mouse)
        } else {
            inside = activeNotchScreenRect(extraMargin: 20).contains(mouse) || approachZoneRect().contains(mouse)
        }
        if inside != isPointerInActiveZone {
            isPointerInActiveZone = inside
            onPointerPresenceChanged?(inside)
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
                self.metrics = NotchScreenMetrics.detect()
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
                let zoneWidth = max(self.metrics.closedWidth + 160, 360)
                let triggerZone = CGRect(
                    x: self.metrics.screenFrame.midX - zoneWidth / 2,
                    y: self.metrics.screenFrame.maxY - 72,
                    width: zoneWidth,
                    height: 72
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
                if !self.activeNotchScreenRect(extraMargin: 10).contains(NSEvent.mouseLocation) {
                    self.onOutsideClick?()
                }
            }
        }
    }

    public func teardown() {
        shrinkWorkItem?.cancel()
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
