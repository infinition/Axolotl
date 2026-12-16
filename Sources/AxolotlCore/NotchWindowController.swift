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
    private var globalDragMonitor: Any?
    private var globalClickMonitor: Any?
    private var shrinkWorkItem: DispatchWorkItem?
    private var dragWakeActive = false

    public private(set) var metrics: NotchScreenMetrics = NotchScreenMetrics.detect()

    public var onExternalDragNearNotch: (() -> Void)?
    public var onOutsideClick: (() -> Void)?
    public var onScreenMetricsChanged: ((NotchScreenMetrics) -> Void)?

    public init() {}

    public func install<Content: View>(rootView: Content) {
        metrics = NotchScreenMetrics.detect()
        let initialSize = CGSize(width: metrics.closedWidth + 44, height: metrics.closedHeight + 8)
        let frame = metrics.panelFrame(for: initialSize, haloPadding: 14)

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
        panel.allowsKeyFocus = requestKeyFocus

        let haloPad: CGFloat = state == .collapsed ? 14 : 30
        let targetFrame = metrics.panelFrame(for: contentSize, haloPadding: haloPad)

        if state == .collapsed {
            let work = DispatchWorkItem { [weak self, weak panel] in
                guard let self, let panel else { return }
                let collapsedFrame = self.metrics.panelFrame(for: contentSize, haloPadding: 14)
                panel.setFrame(collapsedFrame, display: true)
            }
            shrinkWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: work)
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
                let work = DispatchWorkItem { [weak panel] in
                    panel?.setFrame(targetFrame, display: true)
                }
                shrinkWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: work)
            }

            if requestKeyFocus {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    public func isCursorInsidePanel() -> Bool {
        guard let panel else { return false }
        return panel.frame.contains(NSEvent.mouseLocation)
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

        globalDragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                if event.type == .leftMouseUp {
                    self.dragWakeActive = false
                    return
                }
                let mouse = NSEvent.mouseLocation
                let zoneWidth = max(self.metrics.closedWidth + 140, 340)
                let triggerZone = CGRect(
                    x: self.metrics.screenFrame.midX - zoneWidth / 2,
                    y: self.metrics.screenFrame.maxY - 64,
                    width: zoneWidth,
                    height: 64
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
                guard let self, let panel = self.panel else { return }
                if !panel.frame.contains(NSEvent.mouseLocation) {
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
