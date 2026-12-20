import AppKit
import AxolotlCore
import Combine

enum WeatherEffect: String, CaseIterable {
    case off, snow, rain
}

@MainActor
final class WeatherLayer {
    private var widgets = false
    private var panels = [NSPanel]()
    private var timer: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var effect: WeatherEffect = .off
    private var ledges = [WeatherWindow]()
    private var resumeAt: TimeInterval = 0
    private var lastFrame: TimeInterval = 0
    private var lastRefresh: TimeInterval = 0

    init() {
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.lastRefresh = 0 }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.panels.isEmpty else { return }
                self.resumeAt = ProcessInfo.processInfo.systemUptime + 0.32
                self.lastRefresh = 0
                for panel in self.panels {
                    (panel.contentView as? PrecipitationView)?.switchSpace()
                }
            }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.screensDidSleepNotification)
            .merge(with: center.publisher(for: NSWorkspace.sessionDidResignActiveNotification))
            .sink { [weak self] _ in self?.clear() }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.panels.isEmpty else { return }
                self.scheduleFrames()
            }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.screensDidWakeNotification)
            .merge(with: center.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification),
                   NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.effect != .off else { return }
                self.display(self.effect, widgets: self.widgets)
            }.store(in: &subscriptions)
    }

    private func clear() {
        timer?.invalidate()
        timer = nil
        panels.forEach { $0.orderOut(nil); $0.contentView = nil }
        panels.removeAll()
        ledges.removeAll()
    }

    func display(_ effect: WeatherEffect, widgets: Bool) {
        self.widgets = widgets
        clear()
        self.effect = effect
        guard effect != .off else { return }
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        for screen in NSScreen.screens {
            let frame = screen.frame
            let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            let view = PrecipitationView(frame: CGRect(origin: .zero, size: frame.size))
            view.offset = CGPoint(x: frame.minX, y: primaryTop - frame.maxY)
            view.rain = effect == .rain
            panel.contentView = view
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        lastFrame = ProcessInfo.processInfo.systemUptime
        lastRefresh = 0
        scheduleFrames()
    }

    private func scheduleFrames() {
        timer?.invalidate()
        let tick = Timer(timeInterval: 1 / (ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 24), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        tick.tolerance = 0.006
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= resumeAt else { lastFrame = now; return }
        let elapsed = now - lastRefresh
        let dragging = NSEvent.pressedMouseButtons != 0
        if elapsed > (dragging ? 0.04 : 0.65) {
            lastRefresh = now
            let windows = CGWindowListCopyWindowInfo(widgets ? .optionOnScreenOnly : [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
            guard let windows else { return }
            let overlays = Set(panels.map { UInt32($0.windowNumber) })
            let next: [WeatherWindow] = windows.compactMap { item in
                guard let layer = item[kCGWindowLayer as String] as? Int,
                      layer == 0 || layer == NSWindow.Level.floating.rawValue || (widgets && layer < 0 && layer > Int(CGWindowLevelForKey(.desktopWindow))),
                      (item[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                      let id = item[kCGWindowNumber as String] as? UInt32, !overlays.contains(id),
                      let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 65, rect.height > 55 else { return nil }
                if layer < 0 {
                    guard let owner = item[kCGWindowOwnerName as String] as? String,
                          !["Finder", "Dock", "Window Server", "WindowManager"].contains(owner),
                          !NSScreen.screens.contains(where: {
                              rect.width >= $0.frame.width * 0.94 && rect.height >= $0.frame.height * 0.85
                          }) else { return nil }
                }
                return WeatherWindow(id: id, frame: rect)
            }
            if next != ledges || resumeAt > 0 {
                resumeAt = 0
                for panel in panels {
                    (panel.contentView as? PrecipitationView)?.update(next, interval: min(elapsed, 0.44))
                }
                ledges = next
            }
        }
        for panel in panels {
            (panel.contentView as? PrecipitationView)?.step(dt: min(now - lastFrame, 0.08), now: now)
        }
        lastFrame = now
    }

    deinit { timer?.invalidate() }
}

private final class PrecipitationView: NSView {
    override var isFlipped: Bool { true }
    var rain = false
    var offset = CGPoint.zero
    private struct Drop {
        var x, y, speed, radius: CGFloat
        var fade: CGFloat = 1
        var landed = false
    }
    private var drops = [Drop]()
    private lazy var shield = RainShield(bounds: bounds, windows: [])
    private lazy var field = WeatherPhysics(width: bounds.width, rain: rain)
    private var fragments = [WeatherPhysics.Fragment]()

    private var coveredByBackdrop = false
    private var switching = false
    private var visibleIDs = Set<UInt32>()
    private var spaces: [(Set<UInt32>, WeatherPhysics)] = []

    func switchSpace() {
        guard !switching else { return }
        switching = true
        fragments.removeAll()
        if !visibleIDs.isEmpty {
            spaces.removeAll { $0.0 == visibleIDs }
            spaces.insert((visibleIDs, field), at: 0)
            if spaces.count > 6 { spaces.removeLast() }
        }
        field = WeatherPhysics(width: bounds.width, rain: rain)
        shield = RainShield(bounds: bounds, windows: [])
        drops.removeAll { $0.landed }
        needsDisplay = true
    }

    func update(_ windows: [WeatherWindow], interval: Double) {
        var local = [WeatherWindow]()
        var obstacles = [CGRect]()
        coveredByBackdrop = false
        // The window server lists frontmost windows first. A maximized
        // background is scenery, but it hides ledges behind it.
        for window in windows {
            let rect = window.frame.offsetBy(dx: -offset.x, dy: -offset.y)
            guard rect.intersects(bounds) else { continue }
            let visible = rect.intersection(bounds)
            if visible.width >= bounds.width * 0.98 && visible.height >= bounds.height * 0.87 {
                if rain {
                    coveredByBackdrop = true
                    break
                }
                continue
            }
            if rain { obstacles.append(rect) }
            guard rect.minY > 0, rect.minY < bounds.height else { continue }
            local.append(WeatherWindow(id: window.id, frame: rect))
        }
        if rain {
            shield = RainShield(bounds: bounds, windows: obstacles)
            fragments.removeAll { particle in
                let point = CGPoint(x: particle.x, y: particle.y)
                return shield.contact(from: point, to: point) == .blocked
            }
        }
        visibleIDs = Set(local.map(\.id))
        if switching {
            switching = false
            if let index = spaces.firstIndex(where: { $0.0 == visibleIDs }) {
                field = spaces.remove(at: index).1
            }
        }
        field.update(local, interval: interval)
        if coveredByBackdrop {
            // Do not turn newly hidden ledges into falling water.
            fragments.removeAll { particle in
                particle.source.map { !visibleIDs.contains($0) } ?? false
            }
            if local.isEmpty { drops.removeAll { $0.landed } }
        }
    }

    func step(dt: Double, now: Double) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let count = min(180, Int(bounds.width / (rain ? 13 : 10)))
        while drops.count < count {
            drops.append(Drop(x: .random(in: 0...bounds.width), y: .random(in: -bounds.height...0),
                              speed: rain ? .random(in: 470...780) : .random(in: 34...85), radius: .random(in: 1...2.6)))
        }
        for i in drops.indices {
            var p = drops[i]
            if p.landed {
                p.fade -= dt * (rain ? 5 : 0.55)
                if rain { p.radius = min(5, p.radius + dt * 15) }
            } else {
                var old = CGPoint(x: p.x, y: p.y)
                p.x += dt * (rain ? -75 : 22 * sin(now + Double(i)))
                p.y += dt * p.speed
                if p.x < 0 { p.x += bounds.width }
                if p.x > bounds.width { p.x -= bounds.width }
                if abs(old.x - p.x) > bounds.width / 2 { old.x = p.x }
                let destination = CGPoint(x: p.x, y: p.y)
                let contact = rain ? shield.contact(from: old, to: destination) : .clear
                if contact == .blocked {
                    p.fade = 0
                } else if case let .top(hit) = contact {
                    p.x = hit.x
                    p.y = field.deposit(x: hit.x, from: old.y, to: hit.y, amount: p.radius * 0.12) ?? hit.y
                    p.landed = true
                } else if let top = field.deposit(x: p.x, from: old.y, to: p.y, amount: rain ? p.radius * 0.12 : p.radius * 1.65) {
                    p.y = top
                    p.landed = true
                    if !rain { p.fade = 0 }
                }
            }
            if p.y > bounds.height || p.fade <= 0 {
                p.x = .random(in: 0...bounds.width)
                p.y = .random(in: -90 ... -10)
                p.radius = .random(in: 1...2.6)
                p.fade = 1
                p.landed = false
            }
            drops[i] = p
        }
        var falling = [WeatherPhysics.Fragment]()
        falling.reserveCapacity(fragments.count)
        for var fragment in fragments {
            let from = CGPoint(x: fragment.x, y: fragment.y)
            fragment.advance(dt)
            if rain {
                switch shield.contact(from: from, to: CGPoint(x: fragment.x, y: fragment.y)) {
                case .blocked: continue
                case let .top(hit):
                    field.deposit(x: hit.x, from: from.y, to: hit.y, amount: fragment.amount)
                    continue
                case .clear: break
                }
            }
            guard fragment.y < bounds.height, fragment.x >= 0, fragment.x < bounds.width else { continue }
            if field.deposit(x: fragment.x, from: from.y, to: fragment.y, amount: fragment.amount,
                             ignoring: fragment.source) == nil {
                falling.append(fragment)
            }
        }
        field.settle(dt: dt)
        for fragment in field.takeFragments() where falling.count < 1500 {
            if coveredByBackdrop, let source = fragment.source, !visibleIDs.contains(source) { continue }
            let count = min(6, max(1, Int(ceil(fragment.amount / 2))))
            for _ in 0..<count {
                var chunk = fragment
                chunk.amount /= CGFloat(count)
                chunk.vx += CGFloat.random(in: rain ? -8...8 : -45...45)
                chunk.vy += CGFloat.random(in: -18...8)
                falling.append(chunk)
            }
        }
        fragments = falling
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        if rain {
            guard !shield.exposed.isEmpty else { return }
            context.clip(to: shield.exposed)
        }
        drawDeposits(context)
        context.setLineWidth(1)
        context.setStrokeColor(NSColor(red: 0.62, green: 0.82, blue: 1, alpha: 0.65).cgColor)
        context.setFillColor(NSColor.white.withAlphaComponent(0.82).cgColor)
        for p in drops where p.y > 0 {
            context.setAlpha(p.fade)
            if rain {
                if p.landed {
                    let lift = 12 * p.fade * (1 - p.fade)
                    for dx in [-p.radius, p.radius] {
                        context.fillEllipse(in: CGRect(x: p.x + dx, y: p.y - lift, width: 1.4, height: 1.4))
                    }
                } else {
                    context.move(to: CGPoint(x: p.x + 1, y: p.y - p.speed * 0.016))
                    context.addLine(to: CGPoint(x: p.x, y: p.y))
                    context.strokePath()
                }
            } else {
                context.fillEllipse(in: CGRect(x: p.x - p.radius, y: p.y - p.radius, width: 2 * p.radius, height: 2 * p.radius))
            }
        }
    }

    private func drawDeposits(_ context: CGContext) {
        let width = field.step
        let liquid = NSColor(red: 0.31, green: 0.69, blue: 1, alpha: 0.36)
        context.setFillColor((rain ? liquid : NSColor.white.withAlphaComponent(0.9)).cgColor)
        let rim = CGMutablePath()
        for (i, c) in field.columns.enumerated() where c.depth > (rain ? 0.75 : 0.08) {
            let x = CGFloat(i) * width
            context.fill(CGRect(x: x, y: c.surface, width: width, height: c.depth))
            if rain && c.depth > 1.5 {
                rim.move(to: CGPoint(x: x, y: c.surface))
                rim.addLine(to: CGPoint(x: x + width, y: c.surface))
            } else if !rain {
                context.fillEllipse(in: CGRect(x: x - 0.5, y: c.surface - 1.5, width: width + 1, height: 3))
            }
        }
        context.setStrokeColor(NSColor(red: 0.68, green: 0.9, blue: 1, alpha: 0.35).cgColor)
        context.addPath(rim)
        context.strokePath()
        if rain { context.setFillColor(NSColor(red: 0.5, green: 0.82, blue: 1, alpha: 0.8).cgColor) }
        for f in fragments {
            let diameter = max(1.5, min(6, 2 * sqrt(f.amount)))
            context.fillEllipse(in: CGRect(x: f.x - diameter / 2, y: f.y, width: diameter,
                                          height: rain ? max(diameter, f.vy * 0.015) : diameter))
        }
    }
}
