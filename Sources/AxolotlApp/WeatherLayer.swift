import AppKit
import Combine

enum WeatherEffect: String, CaseIterable {
    case off, snow, rain
}

@MainActor
final class WeatherLayer {
    private var panels = [NSPanel]()
    private var timer: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var effect: WeatherEffect = .off
    private var ledges = [CGRect]()
    private var lastFrame: TimeInterval = 0
    private var lastRefresh: TimeInterval = 0

    init() {
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.screensDidSleepNotification)
            .merge(with: center.publisher(for: NSWorkspace.sessionDidResignActiveNotification))
            .sink { [weak self] _ in self?.clear() }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.screensDidWakeNotification)
            .merge(with: center.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification),
                   NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.effect != .off else { return }
                self.display(self.effect)
            }.store(in: &subscriptions)
    }

    private func clear() {
        timer?.invalidate()
        timer = nil
        panels.forEach { $0.orderOut(nil); $0.contentView = nil }
        panels.removeAll()
        ledges.removeAll()
    }

    func display(_ effect: WeatherEffect) {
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
        let tick = Timer(timeInterval: 1 / 24, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        tick.tolerance = 0.006
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastRefresh > 0.6 {
            lastRefresh = now
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
            ledges = (windows ?? []).compactMap { item in
                guard item[kCGWindowLayer as String] as? Int == 0,
                      item[kCGWindowOwnerPID as String] as? Int32 != ProcessInfo.processInfo.processIdentifier,
                      let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 90, rect.height > 60 else { return nil }
                return rect
            }
        }
        for panel in panels {
            (panel.contentView as? PrecipitationView)?.step(dt: min(now - lastFrame, 0.08), now: now, ledges: ledges)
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

    func step(dt: Double, now: Double, ledges: [CGRect]) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let count = min(210, Int(bounds.width / 9))
        while drops.count < count {
            drops.append(Drop(x: .random(in: 0...bounds.width), y: .random(in: -bounds.height...0),
                              speed: rain ? .random(in: 470...780) : .random(in: 34...85), radius: .random(in: 1...2.6)))
        }
        for i in drops.indices {
            var p = drops[i]
            if p.landed {
                p.fade -= dt * (rain ? 5 : 0.55)
                if rain { p.radius += dt * 30 }
            } else {
                let old = p.y
                p.x += dt * (rain ? -75 : 22 * sin(now + Double(i)))
                p.y += dt * p.speed
                if p.x < 0 { p.x += bounds.width }
                if p.x > bounds.width { p.x -= bounds.width }
                for rect in ledges {
                    let top = rect.minY - offset.y
                    if old < top && p.y >= top && (rect.minX...rect.maxX).contains(p.x + offset.x) {
                        p.y = top
                        p.landed = true
                    }
                }
            }
            if p.y > bounds.height || p.fade <= 0 {
                p.x = .random(in: 0...bounds.width)
                p.y = -10
                p.fade = 1
                p.landed = false
            }
            drops[i] = p
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.setLineWidth(1)
        context.setStrokeColor(NSColor(red: 0.62, green: 0.82, blue: 1, alpha: 0.65).cgColor)
        context.setFillColor(NSColor.white.withAlphaComponent(0.82).cgColor)
        for p in drops where p.y > 0 {
            context.setAlpha(p.fade)
            if rain {
                if p.landed {
                    context.strokeEllipse(in: CGRect(x: p.x - p.radius, y: p.y - 1, width: 2 * p.radius, height: 2))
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
}
