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
        if spin { copy.rotation = (rotation + 1) % 4 }
        guard copy.fits else { return false }
        self = copy
        return true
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

private class ReefPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
enum CoralDesktop {
    static var panel: NSPanel?
    static func show(_ catalog: LocalizationCatalog, _ palette: AxolotlPalette) {
        if let panel { panel.makeKeyAndOrderFront(nil); return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? .main else { return }
        let area = screen.visibleFrame.insetBy(dx: 20, dy: 20)
        let h = min(area.height, 600), w = min(360, area.width)
        let frame = CGRect(x: area.maxX - w, y: area.midY - h / 2, width: w, height: h)
        let window = ReefPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.isMovableByWindowBackground = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: CoralBoard(catalog: catalog, palette: palette))
        panel = window
        window.makeKeyAndOrderFront(nil)
    }

    static func close() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

private struct CoralBoard: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    @State private var reef = Reef()
    @State private var playing = false
    @AppStorage("corals.best") private var best = 0
    @AppStorage("corals.alpha") private var alpha = 0.72
    @FocusState private var focus: Bool

    var body: some View {
        VStack {
            HStack {
                Text(catalog.text("game_corals_title")).bold()
                Spacer()
                Text(catalog.format("arcade_score", reef.score))
                Button { CoralDesktop.close() } label: { Image(systemName: "xmark.circle.fill") }
            }
            HStack {
                Text(catalog.format("arcade_best", best))
                Spacer()
                Image(systemName: "circle.lefthalf.filled")
                Slider(value: $alpha, in: 0.12...0.95).frame(width: 92).tint(palette.accent)
                Button { CoralDesktop.panel?.level = CoralDesktop.panel?.level == .floating ? .normal : .floating } label: { Image(systemName: "pin") }
            }
            Canvas { c,s in
                let step = min(s.width / 8, s.height / 13)
                let colors = [Color.clear, Color.teal, Color.orange, Color.indigo, Color.green]
                var board = reef.cells
                if !reef.lost {
                    for (i,p) in reef.points.enumerated() { board[p.1*8+p.0] = reef.pair[i] }
                }
                for (i,n) in board.enumerated() {
                    let rect = CGRect(x: s.width/2 + CGFloat(i%8-4)*step, y: CGFloat(i/8)*step, width: step, height: step)
                    let shape = Path(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: step * 0.3)
                    c.fill(shape, with: .color(n == 0 ? .white.opacity(0.08) : colors[n]))
                    if n > 0 {
                        c.draw(Image(systemName: ["","circle","triangle","diamond","star"][n]), in: rect.insetBy(dx: step*0.28, dy: step*0.28))
                    }
                }
            }
            Text(catalog.text("corals_help")).font(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button(catalog.text(reef.lost ? "corals_again" : playing ? "cenote_pause" : "arcade_play")) {
                if reef.lost { reef = Reef() }
                playing.toggle()
                focus = true
            }.padding(7).background(palette.accentFill, in: Capsule()).foregroundStyle(palette.onAccent)
        }.padding(15).foregroundStyle(.white).buttonStyle(.plain)
        .background(.black.opacity(alpha), in: RoundedRectangle(cornerRadius: 22))
        .focusable().focusEffectDisabled().focused($focus).onAppear { focus = true }
        .onKeyPress { event in
            if event.key == .escape { playing = false; return .handled }
            guard playing else { return .ignored }
            switch event.key {
            case .leftArrow: reef.move(-1, 0)
            case .rightArrow: reef.move(1, 0)
            case .upArrow: reef.move(0, 0, spin: true)
            case .downArrow: reef.fall()
            case .space: reef.fall(drop: true)
            default: return .ignored
            }
            return .handled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { event in
            if event.object as? NSWindow === CoralDesktop.panel { playing = false }
        }
        .onChange(of: reef.score) { _, value in best = max(best, value) }
        .onChange(of: reef.lost) { _, lost in if lost { playing = false } }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(max(165, 720 - reef.score / 4))) } catch { return }
                if playing { reef.fall() }
            }
        }
    }
}
