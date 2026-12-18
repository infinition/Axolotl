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

public struct NotchDisplayInfo: Equatable, Sendable {
    public let id: String
    public let metrics: NotchScreenMetrics

    public init(id: String, metrics: NotchScreenMetrics) {
        self.id = id
        self.metrics = metrics
    }
}

@MainActor
public final class NotchWindowController {
    public static let canvasSize = CGSize(width: 680, height: 590)

    public typealias RootViewProvider = @MainActor (NotchDisplayInfo) -> AnyView

    private final class PanelRecord {
        let id: String
        var metrics: NotchScreenMetrics
        let panel: KeyableNotchPanel
        let host: NotchPassthroughHostingView<AnyView>
        var activeContentSize: CGSize
        var activeState: NotchExpansionState = .collapsed
        var mouseIgnoreWorkItem: DispatchWorkItem?

        init(
            id: String,
            metrics: NotchScreenMetrics,
            panel: KeyableNotchPanel,
            host: NotchPassthroughHostingView<AnyView>,
            activeContentSize: CGSize
        ) {
            self.id = id
            self.metrics = metrics
            self.panel = panel
            self.host = host
            self.activeContentSize = activeContentSize
        }
    }

    private var records: [String: PanelRecord] = [:]
    private var recordOrder: [String] = []
    private var rootViewProvider: RootViewProvider?

    private var screenObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalDragMonitor: Any?
    private var globalClickMonitor: Any?

    private var dragWakeActive = false
    private var currentZone: PointerNotchZone = .outside
    private var currentZoneDisplayID: String?

    public var onPointerZoneChanged: ((PointerNotchZone, String?) -> Void)?
    public var onExternalDragNearNotch: ((String) -> Void)?
    public var onOutsideClick: (() -> Void)?
    public var onDisplaysChanged: (([NotchDisplayInfo]) -> Void)?

    public init() {}

    public func install(rootViewProvider: @escaping RootViewProvider) {
        self.rootViewProvider = rootViewProvider
        let infos = currentDisplays()
        syncPanels(with: infos)
        onDisplaysChanged?(infos)
        startObservers()
    }

    public func updatePanel(
        displayID: String,
        contentSize: CGSize,
        state: NotchExpansionState,
        requestKeyFocus: Bool
    ) {
        guard let record = records[displayID] else { return }
        record.mouseIgnoreWorkItem?.cancel()
        record.activeContentSize = contentSize
        record.activeState = state
        syncHitRect(for: record)

        let panel = record.panel
        if state == .collapsed {
            panel.allowsKeyFocus = false
            if panel.isKeyWindow {
                panel.resignKey()
            }
            let work = DispatchWorkItem { [weak record, weak panel] in
                guard let record, let panel, record.activeState == .collapsed else { return }
                panel.ignoresMouseEvents = true
            }
            record.mouseIgnoreWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        } else {
            panel.ignoresMouseEvents = false
            panel.allowsKeyFocus = true
            if requestKeyFocus {
                if !NSApp.isActive {
                    NSApp.activate(ignoringOtherApps: true)
                }
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
    }

    public func isCursorInsidePanel() -> Bool {
        let mouse = NSEvent.mouseLocation
        return records.values.contains { record in
            activeNotchScreenRect(for: record, extraMargin: 22).contains(mouse)
        }
    }

    public func isCursorInsideActivePanel(extraMargin: CGFloat) -> Bool {
        let mouse = NSEvent.mouseLocation
        return records.values.contains { record in
            activeNotchScreenRect(for: record, extraMargin: extraMargin).contains(mouse)
        }
    }

    public func currentPointerZone(for displayID: String) -> PointerNotchZone {
        guard let record = records[displayID] else { return .outside }
        return pointerZone(for: record, mouse: NSEvent.mouseLocation)
    }

    public func displayID(underCursor point: NSPoint) -> String? {
        for id in recordOrder {
            if let record = records[id], record.metrics.screenFrame.contains(point) {
                return id
            }
        }
        return nil
    }

    public func resetPointerTracking() {
        currentZone = .outside
        currentZoneDisplayID = nil
    }

    private static func screenID(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return "display-\(number.uint32Value)"
        }
        let frame = screen.frame
        return "display-\(Int(frame.origin.x))-\(Int(frame.origin.y))-\(Int(frame.width))x\(Int(frame.height))"
    }

    private func currentDisplays() -> [NotchDisplayInfo] {
        var seenFrames = Set<String>()
        var infos: [NotchDisplayInfo] = []
        for screen in NSScreen.screens {
            let frame = screen.frame
            let frameKey = "\(Int(frame.origin.x)),\(Int(frame.origin.y)),\(Int(frame.width)),\(Int(frame.height))"
            if seenFrames.contains(frameKey) {
                continue
            }
            seenFrames.insert(frameKey)
            infos.append(
                NotchDisplayInfo(
                    id: Self.screenID(for: screen),
                    metrics: NotchScreenMetrics.detect(for: screen)
                )
            )
        }
        return infos
    }

    private func canvasFrame(for metrics: NotchScreenMetrics) -> CGRect {
        let w = min(Self.canvasSize.width, metrics.screenFrame.width)
        let h = min(Self.canvasSize.height, metrics.screenFrame.height - 20)
        return CGRect(
            x: (metrics.screenFrame.midX - w / 2).rounded(),
            y: (metrics.screenFrame.maxY - h).rounded(),
            width: w.rounded(),
            height: h.rounded()
        )
    }

    private func makeRecord(for info: NotchDisplayInfo, provider: RootViewProvider) -> PanelRecord {
        let frame = canvasFrame(for: info.metrics)
        let panel = KeyableNotchPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 3)
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = true

        let host = NotchPassthroughHostingView(rootView: provider(info))
        host.frame = CGRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        let record = PanelRecord(
            id: info.id,
            metrics: info.metrics,
            panel: panel,
            host: host,
            activeContentSize: CGSize(width: info.metrics.closedWidth, height: info.metrics.closedHeight)
        )
        syncHitRect(for: record)

        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        return record
    }

    private func syncPanels(with infos: [NotchDisplayInfo]) {
        let incoming = Set(infos.map(\.id))
        for id in recordOrder where !incoming.contains(id) {
            removeRecord(id)
        }

        var newOrder: [String] = []
        for info in infos {
            newOrder.append(info.id)
            if let record = records[info.id] {
                if record.metrics != info.metrics {
                    record.metrics = info.metrics
                    let frame = canvasFrame(for: info.metrics)
                    record.panel.setFrame(frame, display: true)
                    record.host.frame = CGRect(origin: .zero, size: frame.size)
                    syncHitRect(for: record)
                }
            } else if let provider = rootViewProvider {
                records[info.id] = makeRecord(for: info, provider: provider)
            }
        }
        recordOrder = newOrder
    }

    private func removeRecord(_ id: String) {
        guard let record = records.removeValue(forKey: id) else { return }
        record.mouseIgnoreWorkItem?.cancel()
        record.panel.orderOut(nil)
        record.panel.contentView = nil
    }

    private func syncHitRect(for record: PanelRecord) {
        let hitWidth = record.activeContentSize.width + 16
        let hitHeight = record.activeContentSize.height + record.metrics.topInset + 14
        record.host.activeHitSize = CGSize(width: hitWidth, height: hitHeight)
    }

    private func activeNotchScreenRect(for record: PanelRecord, extraMargin: CGFloat) -> CGRect {
        let width = record.activeContentSize.width + extraMargin * 2
        let height = record.activeContentSize.height + extraMargin + record.metrics.topInset
        return CGRect(
            x: record.metrics.screenFrame.midX - width / 2,
            y: record.metrics.screenFrame.maxY - height,
            width: width,
            height: height
        )
    }

    private func pointerZone(for record: PanelRecord, mouse: NSPoint) -> PointerNotchZone {
        if record.activeState == .expanded {
            if activeNotchScreenRect(for: record, extraMargin: 24).contains(mouse)
                || record.metrics.hoverTriggerRect().contains(mouse) {
                return .insideNotch
            }
            return .outside
        }
        if record.metrics.hoverTriggerRect().contains(mouse) {
            return .insideNotch
        }
        if record.metrics.approachRect().contains(mouse) {
            return .approaching
        }
        return .outside
    }

    private func computePointerTarget(for mouse: NSPoint) -> (zone: PointerNotchZone, displayID: String?) {
        var approachingID: String?
        for id in recordOrder {
            guard let record = records[id] else { continue }
            let zone = pointerZone(for: record, mouse: mouse)
            if zone == .insideNotch {
                return (.insideNotch, id)
            }
            if zone == .approaching, approachingID == nil {
                approachingID = id
            }
        }
        if let approachingID {
            return (.approaching, approachingID)
        }
        return (.outside, nil)
    }

    private func evaluatePointerLocation() {
        let target = computePointerTarget(for: NSEvent.mouseLocation)
        if target.zone != currentZone || target.displayID != currentZoneDisplayID {
            currentZone = target.zone
            currentZoneDisplayID = target.displayID
            onPointerZoneChanged?(target.zone, target.displayID)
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
                let infos = self.currentDisplays()
                self.syncPanels(with: infos)
                self.onDisplaysChanged?(infos)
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
                for id in self.recordOrder {
                    guard let record = self.records[id] else { continue }
                    let metrics = record.metrics
                    let zoneWidth = max(metrics.closedWidth + 180, 380)
                    let triggerZone = CGRect(
                        x: metrics.screenFrame.midX - zoneWidth / 2,
                        y: metrics.screenFrame.maxY - 84,
                        width: zoneWidth,
                        height: 84
                    )
                    if triggerZone.contains(mouse) {
                        if !self.dragWakeActive {
                            let pasteboard = NSPasteboard(name: .drag)
                            if pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
                                self.dragWakeActive = true
                                self.onExternalDragNearNotch?(id)
                            }
                        }
                        break
                    }
                }
            }
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.isCursorInsideActivePanel(extraMargin: 12) {
                    self.onOutsideClick?()
                }
            }
        }
    }

    public func teardown() {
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
        for id in recordOrder {
            removeRecord(id)
        }
        recordOrder = []
        records = [:]
    }
}
