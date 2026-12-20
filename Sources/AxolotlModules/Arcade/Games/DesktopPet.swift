import AppKit
import AxolotlCore
import AxolotlKit
import SwiftUI
import Combine

@MainActor
public final class DesktopPet: ObservableObject {
    public static let shared = DesktopPet()
    @Published public private(set) var mode: String?
    @Published private var gaze = CGPoint.zero
    @Published private var reach: CGFloat = 0
    @Published private(set) var score = 0
    private var monitors = [Any]()
    private var activation: AnyCancellable?
    private var task: Task<Void, Never>?
    private var panel: NSPanel?
    private var last = 0.0, lunge = 0.0
    private var origin = CGPoint.zero
    private var armed = true

    public func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        activation = nil
        task?.cancel()
        task = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        mode = nil
    }

    func start(_ id: String, palette: AxolotlPalette) {
        stop()
        mode = id
        score = 0
        reach = 0
        armed = true
        let box = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 84, height: 66), styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        box.isOpaque = false
        box.backgroundColor = .clear
        box.ignoresMouseEvents = true
        box.hasShadow = false
        box.level = .statusBar
        box.hidesOnDeactivate = false
        box.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        panel = box
        if id == "hunter" {
            box.contentView = NSHostingView(rootView: Eyes(pet: self, accent: palette.accent))
            if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in self?.track() }) { monitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in self?.track(); return event }) { monitors.append(local) }
            track()
        } else {
            box.contentView = NSHostingView(rootView: Climber(accent: palette.accent))
            activation = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
                .receive(on: RunLoop.main).sink { [weak self] _ in self?.follow() }
            follow()
        }
    }

    private func home(_ screen: NSScreen) -> CGPoint {
        let metrics = NotchScreenMetrics.detect(for: screen)
        return CGPoint(x: screen.frame.midX - 42, y: screen.frame.maxY - metrics.topInset - metrics.closedHeight - 63)
    }

    private func track() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - last > 1/30, let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        last = now
        let base = home(screen)
        if base != origin || !panel.isVisible {
            origin = base
            panel.setFrameOrigin(base)
            panel.orderFrontRegardless()
        }
        let dx = NSEvent.mouseLocation.x - base.x - 42
        let dy = base.y + 52 - NSEvent.mouseLocation.y
        let length = max(1, hypot(dx, dy))
        let next = CGPoint(x: (dx / length * 4).rounded(), y: (dy / length * 3).rounded())
        if gaze != next { gaze = next }
        if length > 100 { armed = true }
        guard armed, length < 60, now - lunge > 1 else { return }
        lunge = now
        armed = false
        withAnimation(.spring(duration: 0.18)) { reach = 1 }
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(165))
            guard !Task.isCancelled, let self else { return }
            if hypot(NSEvent.mouseLocation.x-base.x-42, NSEvent.mouseLocation.y-base.y-52) < 52 { self.score += 1 }
            withAnimation(.easeOut(duration: 0.26)) { self.reach = 0 }
        }
    }

    private func follow() {
        task?.cancel()
        guard let panel else { return }
        if panel.isVisible, let screen = panel.screen {
            let home = home(screen)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                panel.animator().setFrameOrigin(home)
            }
            score += 1
        }
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
            try? await Task.sleep(for: .milliseconds(480))
            var phase: CGFloat = 0
            while !Task.isCancelled, self?.mode == "climb" {
                if let origin = self?.climberOrigin(phase: phase) {
                    await Self.moveClimber(panel, to: origin)
                    phase += 0.043
                } else {
                    panel.orderOut(nil)
                }
                let delay: Duration = panel.isVisible ? .milliseconds(25) : .milliseconds(900)
                try? await Task.sleep(for: delay)
            }
        }
    }

    private func climberOrigin(phase: CGFloat) -> CGPoint? {
        guard let rect = activeWindow(),
              let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) else { return nil }
        let top = min(screen.visibleFrame.maxY - 28, rect.maxY)
        let travel = (rect.width / 2 - 35) * sin(phase)
        let bounce = abs(sin(phase * 18)) * 3
        return CGPoint(x: rect.midX - 42 + travel, y: top - 36 + bounce)
    }

    private static func moveClimber(_ panel: NSPanel, to origin: CGPoint) async {
        if !panel.isVisible {
            panel.setFrameOrigin(CGPoint(x: origin.x, y: origin.y - 26))
            panel.orderFrontRegardless()
        }
        await NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().setFrameOrigin(origin)
        }
    }

    private func activeWindow() -> CGRect? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] else { return nil }
        for item in info where item[kCGWindowOwnerPID as String] as? Int32 == pid && item[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                  var rect = CGRect(dictionaryRepresentation: bounds), rect.width > 140, rect.height > 100 else { continue }
            rect.origin.y = (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY
            return rect
        }
        return nil
    }

    private struct Eyes: View {
        @ObservedObject var pet: DesktopPet
        let accent: Color
        var body: some View {
            ZStack(alignment: .top) {
                Capsule().fill(accent).frame(width: 11, height: 34).offset(y: -24 + pet.reach*41)
                Image(systemName: "pawprint.fill").foregroundStyle(accent).font(.system(size: 24))
                    .offset(x: pet.gaze.x * 5, y: 2+pet.reach*36)
                HStack(spacing: 5) {
                    ForEach(0..<2, id: \.self) { _ in
                        Ellipse().fill(.white).frame(width: 16, height: 13)
                            .overlay(Circle().fill(.black).frame(width: 7).offset(x: pet.gaze.x, y: pet.gaze.y))
                    }
                }.padding(7).background(.black, in: RoundedRectangle(cornerRadius: 12))
            }.frame(width: 84, height: 66, alignment: .top).clipped()
        }
    }

    private struct Climber: View {
        let accent: Color
        var body: some View {
            ZStack {
                ForEach([-1,1], id: \.self) { sign in
                    ForEach(-1...1, id: \.self) { j in
                        Capsule().fill(accent).frame(width: 12, height: 4).rotationEffect(.degrees(Double(sign*j*28)))
                            .offset(x: CGFloat(sign*18), y: CGFloat(j*6))
                    }
                }
                RoundedRectangle(cornerRadius: 12).fill(AccentColor(accent).color(lighten: 0.6)).frame(width: 32, height: 23)
                HStack(spacing: 11) { Circle().frame(width: 4); Circle().frame(width: 4) }.foregroundStyle(.black)
                Image(systemName: "chevron.down").font(.system(size: 6, weight: .heavy)).foregroundStyle(.black).offset(y: 4)
                HStack(spacing: 13) { Circle().frame(width: 7); Circle().frame(width: 7) }.foregroundStyle(accent).offset(y: 11)
            }.shadow(radius: 2)
        }
    }
}

struct PetControls: View {
    @ObservedObject var pet = DesktopPet.shared
    let game: String
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let back: () -> Void
    let fold: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button(action: back) { Label(catalog.text("arcade_back"), systemImage: "chevron.left") }
                Spacer()
                Text(catalog.format("arcade_score", pet.score))
            }
            Image(systemName: game == "hunter" ? "eyes" : "macwindow").font(.system(size: 36)).foregroundStyle(palette.accent)
            Text(catalog.text("game_" + game + "_subtitle")).multilineTextAlignment(.center)
            Button(catalog.text(pet.mode == game ? "rhythm_stop" : "arcade_play")) {
                if pet.mode == game { pet.stop() }
                else { pet.start(game, palette: palette); back(); fold() }
            }.foregroundStyle(palette.onAccent).padding(8).background(palette.accentFill, in: Capsule())
        }.buttonStyle(.plain)
    }
}
