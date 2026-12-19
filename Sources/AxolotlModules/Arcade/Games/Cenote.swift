import AxolotlKit
import SwiftUI

struct Cenote {
    struct Gate {
        var x, center: CGFloat
        var passed = false
        var gem = true
    }
    var gates = [Gate(x: 318, center: 128), Gate(x: 520, center: 178)]
    var y: CGFloat = 142
    var velocity: CGFloat = 0
    var distance: CGFloat = 0
    var score = 0
    var lost = false
    var gap: CGFloat { max(52, 73 - CGFloat(score) * 0.6) }

    mutating func swim() { velocity = -165 }

    mutating func step(_ delta: CGFloat) {
        guard !lost else { return }
        let dt = min(0.04, max(0, delta))
        velocity = min(238, velocity + 455 * dt)
        y += velocity * dt
        let travel = (95 + min(82, CGFloat(score) * 2.2)) * dt
        distance += travel
        if y < 14 || y > 270 { lost = true; return }
        for i in gates.indices {
            gates[i].x -= travel
            let dx = abs(gates[i].x - 116)
            let dy = abs(y - gates[i].center)
            if dx < 34 && dy > gap - 10 { lost = true; return }
            if gates[i].gem && dx < 19 && dy < 19 { gates[i].gem = false; score += 1 }
            if !gates[i].passed && gates[i].x < 82 { gates[i].passed = true; score += 1 }
        }
        if let last = gates.last, last.x < 370 {
            let center = max(83, min(201, last.center + CGFloat.random(in: -72...72)))
            gates.append(Gate(x: last.x + 202, center: center))
        }
        gates.removeAll { $0.x < -42 }
    }
}

struct CenoteView: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let back: () -> Void
    let pulse: (HaloPulseKind) -> Void
    @State private var world = Cenote()
    @State private var running = false
    @AppStorage("cenote.best") private var best = 0
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: back) { Label(catalog.text("arcade_back"), systemImage: "chevron.left") }
                Spacer()
                Text(catalog.format("arcade_score", world.score)).monospacedDigit()
                Text(catalog.format("arcade_best", best)).foregroundStyle(palette.secondaryAccent)
                Spacer()
                Button(catalog.text(running ? "cenote_pause" : "arcade_play")) { running ? (running = false) : swim() }
            }
            Canvas { context, size in
                context.scaleBy(x: size.width / 512, y: size.height / 284)
                Self.draw(world, accent: palette.accent, in: &context)
            }
            .frame(width: 512, height: 284)
            .overlay(alignment: .bottom) {
                if !running {
                    Text(catalog.text(world.lost ? "cenote_again" : "cenote_hint"))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.black.opacity(0.78), in: Capsule()).padding(.bottom, 17)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle()).onTapGesture { swim() }
        }
        .buttonStyle(.plain).foregroundStyle(palette.foreground)
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .focusable().focusEffectDisabled().focused($focus)
        .onAppear { focus = true }
        .onKeyPress(.space, phases: .down) { _ in swim(); return .handled }
        .onDisappear { running = false }
        .task(id: running) {
            guard running else { return }
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled, running else { return }
                let now = ProcessInfo.processInfo.systemUptime
                world.step(now - last)
                last = now
                if world.score > best { best = world.score }
                if world.lost { running = false; pulse(.alert); return }
            }
        }
    }

    private func swim() {
        focus = true
        if world.lost { world = Cenote() }
        running = true
        world.swim()
    }

    static func draw(_ world: Cenote, accent: Color, in c: inout GraphicsContext) {
        let sea = Color(red: 0.016, green: 0.09, blue: 0.19)
        let teal = Color(red: 0.025, green: 0.51, blue: 0.56)
        let rock = Color(red: 0.035, green: 0.145, blue: 0.22)
        let t = world.distance
        func polygon(_ points: [CGPoint]) -> Path {
            var p = Path()
            p.addLines(points)
            p.closeSubpath()
            return p
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
        }
        c.fill(Path(CGRect(x: 0, y: 0, width: 512, height: 284)), with: .linearGradient(
            Gradient(colors: [.mint, teal, sea]), startPoint: CGPoint(x: 175, y: -18), endPoint: CGPoint(x: 260, y: 270)))
        for i in 0..<8 {
            let x = CGFloat(i) * 72 + 28 * sin(t / 180 + CGFloat(i * 42))
            c.fill(polygon([.init(x: x, y: 0), .init(x: x + 17, y: 0),
                            .init(x: x - 65, y: 282), .init(x: x - 170, y: 282)]), with: .color(.cyan.opacity(0.075)))
        }
        for layer in 1...3 {
            for i in 0..<26 {
                let x = CGFloat(i * 24) - (t * CGFloat(layer) / 9).truncatingRemainder(dividingBy: 24) - 25
                let h = CGFloat(24 + (4 - layer) * 15) + 22 * sin((x + t * CGFloat(layer) / 9) * 0.067)
                c.fill(polygon([.init(x: x - 24, y: 284), .init(x: x, y: 284 - h), .init(x: x + 38, y: 284)]),
                       with: .color(sea.opacity(0.14 * Double(layer))))
            }
        }
        for i in 0..<76 {
            let x = CGFloat((i * 197) % 530) + 5 * sin(t / 56 + CGFloat(i))
            let y = 286 - (CGFloat(i * 43) + t * 0.28).truncatingRemainder(dividingBy: 290)
            let r = CGFloat(i % 5 + 1)
            c.stroke(oval(x, y, r, r), with: .color(.white.opacity(0.26)), lineWidth: 0.7)
        }
        for gate in world.gates {
            for top in [true, false] {
                var ctx = c
                let direction: CGFloat = top ? 1 : -1
                let length = top ? gate.center - world.gap : 284 - gate.center - world.gap
                ctx.translateBy(x: gate.x, y: top ? 0 : 284)
                ctx.scaleBy(x: 1, y: direction)
                let pillar = polygon([.init(x: -38,y: 0), .init(x: -24,y: length * 0.5), .init(x: -25,y: length - 18),
                                      .init(x: -8,y: length), .init(x: 7,y: length - 7), .init(x: 16,y: length - 1),
                                      .init(x: 27,y: length * 0.56), .init(x: 35,y: 0)])
                ctx.fill(pillar, with: .linearGradient(Gradient(colors: [teal, rock, sea]),
                        startPoint: .init(x: -35,y: 0), endPoint: .init(x: 20,y: 0)))
                ctx.stroke(pillar, with: .color(.mint.opacity(0.48)), lineWidth: 1.2)
                for j in 0..<6 {
                    ctx.fill(oval(CGFloat(j * 7 - 20), length - CGFloat(j % 3 * 6 + 14), 3, 5),
                             with: .color(.mint.opacity(0.68)))
                }
            }
            if gate.gem {
                c.fill(oval(gate.x, gate.center, 30, 30), with: .color(.yellow.opacity(0.15)))
                c.fill(oval(gate.x, gate.center, 11, 11), with: .color(.yellow))
                c.fill(oval(gate.x - 2, gate.center - 2, 4, 4), with: .color(.white))
            }
        }
        var body = c
        body.translateBy(x: 116, y: world.y)
        body.rotate(by: .radians(Double(world.velocity / 510)))
        let skin = AccentColor(accent).color(lighten: 0.42)
        let wave = 6 * sin(t / 12)
        body.fill(polygon([.init(x: -7,y: -5), .init(x: -33,y: wave - 5), .init(x: -26,y: wave + 7), .init(x: -5,y: 7)]),
                  with: .color(skin))
        body.fill(oval(-8, 1, 26, 15), with: .color(skin))
        body.fill(oval(-11, 9 + wave * 0.4, 9, 5), with: .color(accent))
        for side: CGFloat in [-1, 1] {
            for j in -1...1 {
                body.fill(oval(5 + side * 14, CGFloat(j * 7), 12, 4.5), with: .color(accent))
            }
        }
        body.fill(oval(5, 0, 27, 24), with: .color(Color(red: 1, green: 0.77, blue: 0.83)))
        for x: CGFloat in [1, 13] {
            body.fill(oval(x, -1, 4.5, 5.5), with: .color(sea))
            body.fill(oval(x + 0.6, -2, 1.6, 1.6), with: .color(.white))
            body.fill(oval(x, 4, 4, 2), with: .color(skin))
        }
        var smile = Path()
        smile.move(to: .init(x: 5, y: 3))
        smile.addQuadCurve(to: .init(x: 9, y: 3), control: .init(x: 7, y: 6))
        body.stroke(smile, with: .color(sea), lineWidth: 1.2)
    }
}
