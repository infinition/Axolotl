import SwiftUI
import AxolotlKit

struct ShoreGolf {
    var position = CGPoint(x: 38, y: 145)
    var velocity = CGVector.zero
    var course = 0, shots = 0
    var won = false
    var moving: Bool { velocity != .zero }
    let hole: CGFloat = 460

    func floor(_ x: CGFloat) -> CGFloat {
        let t = max(0, min(1, (x - 90) / 315))
        let wave = sin(t * .pi)
        return 151 - wave * (34 + 22 * sin(t * CGFloat(course % 3 + 2) * .pi + CGFloat(course)))
    }

    mutating func shoot(_ drag: CGSize) {
        guard !won, !moving, hypot(drag.width, drag.height) > 3 else { return }
        shots += 1
        velocity = CGVector(dx: min(560, max(-560, -drag.width * 4.8)), dy: min(-18, max(-445, -drag.height * 5.2)))
    }

    mutating func advance(_ dt: CGFloat) {
        guard moving else { return }
        velocity.dy += 690 * dt
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
        if position.x < 6 || position.x > 506 {
            position.x = min(506, max(6, position.x))
            velocity.dx *= -0.56
        }
        if position.y < 6 { position.y = 6; velocity.dy = abs(velocity.dy) * 0.52 }
        let base = floor(position.x) - 6
        if abs(position.x - hole) < 10 && position.y >= base - 2 && abs(velocity.dx) < 174 && abs(velocity.dy) < 220 {
            won = true
            position = CGPoint(x: hole, y: base + 9)
            velocity = .zero
        } else if position.y >= base {
            position.y = base
            let slope = (floor(position.x + 1) - floor(position.x - 1)) * 0.5
            let normal = (velocity.dy - velocity.dx * slope) / (1 + slope * slope)
            if normal > 0 {
                velocity.dx += 1.43 * normal * slope
                velocity.dy -= 1.43 * normal
            }
            if abs(normal) < 22 {
                velocity.dx *= exp(-dt * 1.38)
                velocity.dy = slope * velocity.dx
                if abs(velocity.dx) < 6 && abs(slope) < 0.15 { velocity = .zero }
            }
        }
    }
}

struct GolfView: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let back: () -> Void
    @State private var golf = ShoreGolf()
    @GestureState private var drag = CGSize.zero

    var body: some View {
        VStack {
            HStack {
                Button(action: back) { Label(catalog.text("arcade_back"), systemImage: "chevron.left") }
                Spacer()
                Text(catalog.format("golf_score", golf.course + 1, golf.shots))
                Spacer()
                Button(catalog.text(golf.won ? "media_next" : "corals_again")) {
                    golf = ShoreGolf(course: golf.course + (golf.won ? 1 : 0))
                }
            }
            Canvas { c,s in
                c.scaleBy(x: s.width / 512, y: s.height / 190)
                c.fill(Path(CGRect(x: 0, y: 0, width: 512, height: 190)), with: .linearGradient(Gradient(colors: [.indigo.opacity(0.35), .teal.opacity(0.55)]), startPoint: .zero, endPoint: CGPoint(x: 380,y: 190)))
                for i in 0..<38 {
                    let p = CGRect(x: i * 87 % 509, y: i * 43 % 87, width: 2, height: 2)
                    c.fill(Path(ellipseIn: p), with: .color(.white.opacity(0.5)))
                }
                var land = Path()
                land.move(to: CGPoint(x: 0, y: 190))
                for i in 0...512 { land.addLine(to: CGPoint(x: CGFloat(i), y: golf.floor(CGFloat(i)))) }
                land.addLine(to: CGPoint(x: 512, y: 190))
                c.fill(land, with: .color(.black.opacity(0.6)))
                c.stroke(land, with: .color(.mint), lineWidth: 3)
                c.fill(Path(ellipseIn: CGRect(x: golf.hole-12, y: 147, width: 24, height: 9)), with: .color(.black))
                c.fill(Path(CGRect(x: golf.hole, y: 92, width: 2, height: 57)), with: .color(.white))
                c.fill(Path(CGRect(x: golf.hole+2, y: 92, width: 22, height: 13)), with: .color(palette.accent))
                if !golf.moving && drag != .zero {
                    var path = golf
                    path.shoot(drag)
                    for i in 0..<110 {
                        path.advance(1 / 120)
                        if i % 6 == 0 { c.fill(Path(ellipseIn: CGRect(x: path.position.x-2, y: path.position.y-2, width: 4, height: 4)), with: .color(.white.opacity(0.7))) }
                    }
                }
                c.fill(Path(ellipseIn: CGRect(x: golf.position.x-6, y: golf.position.y-6, width: 12, height: 12)), with: .color(.white))
            }.frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
            .gesture(DragGesture().updating($drag) { value, state, _ in state = value.translation }.onEnded { golf.shoot($0.translation) })
            Text(catalog.text(golf.won ? "golf_win" : "golf_help")).foregroundStyle(palette.secondaryAccent)
        }.font(.system(size: 12, weight: .medium)).buttonStyle(.plain)
        .task(id: golf.moving) {
            while golf.moving && !Task.isCancelled {
                for _ in 0..<4 { golf.advance(1 / 120) }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }
}
