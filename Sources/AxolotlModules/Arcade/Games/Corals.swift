import AxolotlKit
import SwiftUI

struct Reef {
    static let width = 8, height = 13
    var cells = Array(repeating: 0, count: width * height)
    var x = 3, y = 0, rotation = 0
    var pair = [Int.random(in: 1...4), Int.random(in: 1...4)]
    var score = 0
    var lost = false

    var points: [(Int, Int)] {
        let d = [(1,0),(0,1),(-1,0),(0,-1)][rotation]
        return [(x,y), (x+d.0,y+d.1)]
    }

    var fits: Bool {
        points.allSatisfy { x,y in
            (0..<Self.width).contains(x) && (0..<Self.height).contains(y) && cells[y * Self.width + x] == 0
        }
    }

    @discardableResult
    mutating func move(_ dx: Int, _ dy: Int, spin: Bool = false) -> Bool {
        guard !lost else { return false }
        var copy = self
        copy.x += dx
        copy.y += dy
        if spin {
            copy.rotation = (rotation + 1) % 4
            if !copy.fits {
                // Pivot around the other pearl when a wall blocks the rotation.
                let partner = copy.points[1]
                copy.x += copy.x - partner.0
                copy.y += copy.y - partner.1
            }
        }
        guard copy.fits else { return false }
        self = copy
        return true
    }

    var landing: [(Int, Int)] {
        guard !lost else { return [] }
        var copy = self
        while copy.move(0, 1) {}
        return copy.points
    }

    mutating func fall(drop: Bool = false) {
        guard !lost else { return }
        if drop { while move(0, 1) {} }
        else if move(0, 1) { return }
        for (i,p) in points.enumerated() { cells[p.1 * Self.width + p.0] = pair[i] }
        resolve()
        x = 3
        y = 0
        rotation = 0
        pair = [.random(in: 1...4), .random(in: 1...4)]
        lost = !fits
    }

    mutating func resolve() {
        let w = Self.width, h = Self.height
        var chain = 1
        while true {
            for x in 0..<w {
                var base = h - 1
                for y in (0..<h).reversed() where cells[y*w+x] != 0 {
                    cells.swapAt(y*w+x, base*w+x)
                    base -= 1
                }
            }
            var visited = Set<Int>(), clear = Set<Int>()
            for seed in cells.indices where cells[seed] != 0 && !visited.contains(seed) {
                var group = [seed], i = 0
                visited.insert(seed)
                while i < group.count {
                    let p = group[i]
                    i += 1
                    for n in [p-1, p+1, p-w, p+w] where cells.indices.contains(n) &&
                        abs(n % w - p % w) <= 1 && cells[n] == cells[p] && visited.insert(n).inserted {
                        group.append(n)
                    }
                }
                if group.count >= 4 { clear.formUnion(group) }
            }
            if clear.isEmpty { return }
            score += clear.count * 10 * chain
            chain += 1
            for index in clear { cells[index] = 0 }
        }
    }
}

@MainActor
final class ReefGame: ObservableObject {
    @Published private(set) var reef = Reef()
    @Published private(set) var playing = false
    @Published var pinned = true

    func toggle() {
        if reef.lost { reef = Reef() }
        playing.toggle()
    }

    func pause() {
        if playing { playing = false }
    }

    @discardableResult
    func input(_ key: UInt16, repeating: Bool = false) -> Bool {
        switch key {
        case 53: pause()
        case 36, 76: if !repeating { toggle() }
        case 123, 124, 125, 126, 49:
            guard playing else { return false }
            switch key {
            case 123: reef.move(-1, 0)
            case 124: reef.move(1, 0)
            case 125: reef.fall()
            case 126: if !repeating { reef.move(0, 0, spin: true) }
            default: if !repeating { reef.fall(drop: true) }
            }
            if reef.lost { pause() }
        default: return false
        }
        return true
    }
}

final class ReefPanel: NSPanel {
    let game = ReefGame()
    override var canBecomeKey: Bool { true }

    override func resignKey() {
        game.pause()
        super.resignKey()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, isKeyWindow,
           event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
           game.input(event.keyCode, repeating: event.isARepeat) { return }
        super.sendEvent(event)
    }

    static func centeredFrame(in visibleFrame: CGRect) -> CGRect {
        let area = visibleFrame.insetBy(dx: 14, dy: 14)
        let width = min(360, area.width)
        let height = min(620, area.height)
        return CGRect(x: area.midX - width / 2, y: area.midY - height / 2,
                      width: width, height: height)
    }

    func fit(on screen: NSScreen) {
        setFrame(Self.centeredFrame(in: screen.visibleFrame), display: true)
    }
}

@MainActor
enum CoralDesktop {
    static var panel: ReefPanel?
    static func show(_ catalog: LocalizationCatalog, _ palette: AxolotlPalette) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? .main else { return }
        if let panel {
            panel.fit(on: screen)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let window = ReefPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.isMovableByWindowBackground = true
        window.level = window.game.pinned ? .floating : .normal
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: CoralBoard(game: window.game, catalog: catalog, palette: palette))
        // AppKit sets the frame. The Canvas ideal size must not grow the window.
        host.sizingOptions = []
        window.contentView = host
        window.fit(on: screen)
        panel = window
        window.makeKeyAndOrderFront(nil)
        if window.isKeyWindow { window.game.toggle() }
    }

    static func close() {
        panel?.game.pause()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

private struct CoralBoard: View {
    @ObservedObject var game: ReefGame
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @AppStorage("corals.best") private var best = 0
    @AppStorage("corals.alpha") private var alpha = 0.72

    private var reef: Reef { game.reef }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(catalog.text("game_corals_title")).font(.headline)
                Spacer()
                Text(catalog.format("arcade_score", reef.score)).monospacedDigit()
                Button { CoralDesktop.close() } label: { Image(systemName: "xmark.circle.fill").frame(width: 24, height: 24) }
                    .help(catalog.text("corals_close"))
            }
            HStack {
                Text(catalog.format("arcade_best", best))
                Spacer()
                Image(systemName: "circle.lefthalf.filled")
                Slider(value: $alpha, in: 0.12...0.95).frame(maxWidth: 92).tint(palette.accent)
                    .accessibilityLabel(catalog.text("corals_alpha"))
                Button {
                    game.pinned.toggle()
                    CoralDesktop.panel?.level = game.pinned ? .floating : .normal
                } label: { Image(systemName: game.pinned ? "pin.fill" : "pin").frame(width: 24, height: 24) }
                    .help(catalog.text(game.pinned ? "corals_unpin" : "favorite"))
            }
            board
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if !game.playing {
                        Button { toggle() } label: {
                            Label(catalog.text(reef.lost ? "corals_again" : "arcade_resume"), systemImage: "play.fill")
                                .font(.headline).padding(14).foregroundStyle(palette.onAccent)
                                .background(palette.accentFill, in: Capsule())
                        }
                    }
                }
            HStack(spacing: 6) {
                control(123, "arrow.left", "corals_left")
                control(126, "rotate.right", "battleship_rotate")
                control(125, "arrow.down", "corals_down")
                control(124, "arrow.right", "corals_right")
                control(49, "arrow.down.to.line", "corals_drop")
                Button { toggle() } label: {
                    Image(systemName: game.playing ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(palette.accentFill, in: RoundedRectangle(cornerRadius: 9))
                        .foregroundStyle(palette.onAccent)
                }.help(catalog.text(game.playing ? "focus_pause" : reef.lost ? "corals_again" : "arcade_resume"))
            }
            Text(catalog.text("corals_help")).font(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.padding(14).foregroundStyle(.white).buttonStyle(.plain)
        .background(.black.opacity(alpha), in: RoundedRectangle(cornerRadius: 22))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            if let panel = CoralDesktop.panel, let screen = panel.screen ?? NSScreen.main { panel.fit(on: screen) }
        }
        .onChange(of: reef.score) { _, value in best = max(best, value) }
        .task(id: game.playing) {
            while game.playing && !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(max(165, 720 - reef.score / 4))) } catch { return }
                if !Task.isCancelled { game.input(125) }
            }
        }
    }

    private func toggle() {
        CoralDesktop.panel?.makeKeyAndOrderFront(nil)
        game.toggle()
    }

    private func control(_ key: UInt16, _ icon: String, _ label: String) -> some View {
        Button { game.input(key) } label: {
            Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 32)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
        }.disabled(!game.playing).help(catalog.text(label)).accessibilityLabel(catalog.text(label))
    }

    private var board: some View {
        Canvas { c,s in
            let step = min(s.width / CGFloat(Reef.width), s.height / CGFloat(Reef.height))
            guard step > 4 else { return }
            let colors = [Color.clear, Color.teal, Color.orange, Color.indigo, Color.green]
            let active = reef.lost ? [] : reef.points.map { $0.1 * Reef.width + $0.0 }
            let landing = reef.landing.map { $0.1 * Reef.width + $0.0 }
            let x = (s.width - CGFloat(Reef.width) * step) / 2
            let y = (s.height - CGFloat(Reef.height) * step) / 2
            for (i,cell) in reef.cells.enumerated() {
                let rect = CGRect(x: x + CGFloat(i % Reef.width) * step, y: y + CGFloat(i / Reef.width) * step, width: step, height: step)
                let shape = Path(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: step * 0.3)
                let index = active.firstIndex(of: i)
                let n = index.map { reef.pair[$0] } ?? cell
                c.fill(shape, with: .color(n == 0 ? .white.opacity(0.08) : colors[n]))
                if n > 0 {
                    if index != nil { c.stroke(shape, with: .color(.white.opacity(0.85)), lineWidth: 1.3) }
                    c.draw(Image(systemName: ["","circle","triangle","diamond","star"][n]), in: rect.insetBy(dx: step*0.28, dy: step*0.28))
                } else if let k = landing.firstIndex(of: i) {
                    c.stroke(shape, with: .color(colors[reef.pair[k]].opacity(0.9)), style: StrokeStyle(lineWidth: 1.5, dash: [4,3]))
                }
            }
        }
    }
}
