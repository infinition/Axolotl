import AxolotlKit
import SwiftUI

struct NotchFriend: View {
    let awake: Bool
    let music: Bool
    let waiting: Bool
    let pulse: HaloPulseKind
    let token: UUID
    let accent: AccentColor?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var gaze = CGPoint.zero
    @State private var petting = false
    @State private var mood: HaloPulseKind = .idle
    @State private var reaction: Task<Void, Never>?

    var body: some View {
        let moving = awake || music || petting || mood != .idle
        TimelineView(.animation(minimumInterval: music ? 1 / 10 : 1 / 15, paused: reduced || !moving || ProcessInfo.processInfo.isLowPowerModeEnabled && !awake)) { tick in
            Canvas { context, size in
                let t = reduced ? 1 : tick.date.timeIntervalSinceReferenceDate
                let beat = sin(t * (music ? 5.2 : 2.8))
                let happy = mood == .success || mood == .drop || (petting && beat > 0.6)
                let alert = waiting || mood == .alert
                let scale = min(size.width / 110, size.height / 72)
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: 0, y: 1 + (moving ? beat * (happy ? 4 : 2) : 3))
                context.rotate(by: .degrees(music && !reduced ? 6 * beat : 0))
                let rose = accent?.color() ?? Color(red: 1, green: 0.32, blue: 0.55)
                let coral = accent?.color(lighten: 0.45) ?? Color(red: 1, green: 0.59, blue: 0.7)
                let ink = Color(red: 0.19, green: 0.055, blue: 0.15)
                let skin = accent?.color(lighten: 0.76) ?? Color(red: 1, green: 0.79, blue: 0.82)
                func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
                    Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
                }
                for side: CGFloat in [-1, 1] {
                    var gills = context
                    gills.scaleBy(x: side, y: 1)
                    for i in -1...1 {
                        var branch = gills
                        branch.translateBy(x: 25, y: CGFloat(i * 9))
                        branch.rotate(by: .degrees(Double(i * 35) - 8 + (moving ? beat * 9 : 0)))
                        branch.fill(oval(12, 0, 27, 9), with: .color(rose))
                        for j in 1...3 {
                            branch.fill(oval(CGFloat(6 + j * 4), -3, 4, 8), with: .color(rose))
                        }
                        branch.fill(oval(14, 0, 17, 3), with: .color(coral))
                    }
                }
                let face = Path(roundedRect: CGRect(x: -34, y: -23, width: 68, height: 48), cornerRadius: 23)
                context.fill(face, with: .linearGradient(Gradient(colors: [skin, coral]),
                                                         startPoint: CGPoint(x: 0, y: -15), endPoint: CGPoint(x: 0, y: 26)))
                context.fill(oval(-8, -16, 11, 4), with: .color(.white.opacity(0.6)))
                for side: CGFloat in [-1, 1] {
                    let x = 18 * side
                    context.fill(oval(x * 1.2, 9, 12, 6), with: .color(rose.opacity(0.7)))
                    if happy || (!moving && !alert) || (!reduced && t.truncatingRemainder(dividingBy: 4.3) < 0.16) {
                        var lid = Path()
                        lid.move(to: CGPoint(x: x - 5, y: 1))
                        lid.addQuadCurve(to: CGPoint(x: x + 5, y: 1), control: CGPoint(x: x, y: happy ? -6 : 6))
                        context.stroke(lid, with: .color(ink), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                    } else {
                        let eyeX = x + gaze.x, eyeY = gaze.y - 1
                        context.fill(oval(eyeX, eyeY, alert ? 13 : 10, alert ? 15 : 12), with: .color(ink))
                        context.fill(oval(eyeX - 1.6, eyeY - 2, 3.6, 3.6), with: .color(.white))
                    }
                    let foot = 23 + (petting && side > 0 ? beat * 5 : 0)
                    context.fill(oval(x, foot, 15, 11), with: .color(skin))
                    context.fill(oval(x, foot + 2, 6, 4), with: .color(coral))
                }
                if alert {
                    context.fill(oval(0, 9, 7, 9), with: .color(ink))
                } else {
                    var smile = Path()
                    smile.move(to: CGPoint(x: -7, y: 6))
                    smile.addQuadCurve(to: CGPoint(x: 7, y: 6), control: CGPoint(x: 0, y: happy ? 20 : 13))
                    context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                if happy || petting || music || alert {
                    let symbol = alert ? "exclamationmark.circle.fill" : (happy || petting ? "heart.fill" : "music.note")
                    context.draw(Image(systemName: symbol), in: CGRect(x: 35, y: -33, width: 15, height: 15))
                }
            }
        }
        .foregroundStyle(waiting ? Color.orange : (accent?.color() ?? Color.pink))
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                gaze = CGPoint(x: max(-3, min(3, (point.x - 20) / 5)), y: max(-2, min(2, (point.y - 12) / 4)))
                if !petting { petting = true }
            case .ended: petting = false; gaze = .zero
            }
        }
        .onChange(of: token) {
            reaction?.cancel()
            mood = pulse
            reaction = Task {
                try? await Task.sleep(for: .seconds(1.6))
                if !Task.isCancelled { mood = .idle }
            }
        }
        .onDisappear { reaction?.cancel() }
    }
}
