import AxolotlKit
import SwiftUI

struct Pearls: Codable, Equatable {
    enum Direction: CaseIterable { case left, right, up, down }
    var cells = [Int](repeating: 0, count: 16)
    var score = 0

    static func fresh() -> Self {
        var board = Self()
        board.spawn()
        board.spawn()
        return board
    }

    mutating func spawn() {
        guard let slot = cells.indices.filter({ cells[$0] == 0 }).randomElement() else { return }
        cells[slot] = Int.random(in: 1...10) == 1 ? 4 : 2
    }

    @discardableResult
    mutating func slide(_ direction: Direction) -> Bool {
        let start = cells
        for line in 0..<4 {
            let slots = (0..<4).map { offset in
                switch direction {
                case .left: line * 4 + offset
                case .right: line * 4 + 3 - offset
                case .up: offset * 4 + line
                case .down: (3 - offset) * 4 + line
                }
            }
            let values = slots.map { start[$0] }.filter { $0 > 0 }
            var index = 0
            for slot in slots {
                guard index < values.count else { cells[slot] = 0; continue }
                let value = values[index]
                index += 1
                if index < values.count && values[index] == value {
                    cells[slot] = value * 2
                    score += cells[slot]
                    index += 1
                } else { cells[slot] = value }
            }
        }
        return start != cells
    }

    var finished: Bool {
        Direction.allCases.allSatisfy { direction in
            var copy = self
            return !copy.slide(direction)
        }
    }

    static func restore() -> Self {
        guard let data = UserDefaults.standard.data(forKey: "pearls.board"),
              let saved = try? JSONDecoder().decode(Self.self, from: data), saved.cells.count == 16,
              (0...1_000_000_000).contains(saved.score),
              saved.cells.allSatisfy({ (0...262144).contains($0) && $0.nonzeroBitCount <= 1 }) else { return .fresh() }
        return saved
    }
}

struct PearlsView: View {
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let back: () -> Void
    let pulse: (HaloPulseKind) -> Void
    @State private var game = Pearls.restore()
    @State private var previous: Pearls?
    @AppStorage("pearls.best") private var best = 0
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: back) { Label(catalog.text("arcade_back"), systemImage: "chevron.left") }
                Spacer()
                Text(catalog.text("game_pearls_title")).font(.headline)
                Spacer()
                Button(catalog.text("checkers_new_game")) { previous = game; game = .fresh() }
            }
            HStack(spacing: 25) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(0..<4, id: \.self) { y in
                        GridRow {
                            ForEach(0..<4, id: \.self) { x in
                                tile(game.cells[y * 4 + x])
                            }
                        }
                    }
                }
                .padding(9).background(Color.indigo.opacity(0.23), in: RoundedRectangle(cornerRadius: 19))
                .gesture(DragGesture(minimumDistance: 14).onEnded {
                    let d = $0.translation
                    move(abs(d.width) > abs(d.height) ? (d.width < 0 ? .left : .right) : (d.height < 0 ? .up : .down))
                })
                VStack(spacing: 11) {
                    Text(catalog.format("arcade_score", game.score)).font(.title3.bold())
                    Text(catalog.format("arcade_best", best)).foregroundStyle(palette.secondaryAccent)
                    Text(catalog.text(game.finished ? "arcade_over" : game.cells.contains(where: { $0 >= 2048 }) ? "pearls_win" : "pearls_hint"))
                        .multilineTextAlignment(.center).foregroundStyle(palette.muted)
                    arrow(.up, "arrow.up")
                    HStack { arrow(.left, "arrow.left"); arrow(.down, "arrow.down"); arrow(.right, "arrow.right") }
                    Button(catalog.text("checkers_undo")) { if let previous { game = previous; self.previous = nil } }
                        .disabled(previous == nil).foregroundStyle(palette.accent)
                }.frame(maxWidth: .infinity)
            }
        }
        .font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(palette.foreground)
        .buttonStyle(.plain).focusable().focusEffectDisabled().focused($focus)
        .onAppear { focus = true }
        .onKeyPress(.leftArrow) { move(.left); return .handled }
        .onKeyPress(.rightArrow) { move(.right); return .handled }
        .onKeyPress(.upArrow) { move(.up); return .handled }
        .onKeyPress(.downArrow) { move(.down); return .handled }
        .onChange(of: game) {
            best = max(best, game.score)
            UserDefaults.standard.set(try? JSONEncoder().encode(game), forKey: "pearls.board")
        }
    }

    private func arrow(_ direction: Pearls.Direction, _ icon: String) -> some View {
        Button { move(direction); focus = true } label: {
            Image(systemName: icon).frame(width: 38, height: 30)
                .background(palette.elevated, in: RoundedRectangle(cornerRadius: 9))
        }
    }

    private func tile(_ value: Int) -> some View {
        let color = Color(hue: max(0.02, 0.57 - log2(Double(max(2, value))) * 0.047), saturation: 0.52, brightness: 1)
        return RoundedRectangle(cornerRadius: 13).fill(value == 0 ? Color.white.opacity(0.07) : color)
            .overlay {
                if value > 0 {
                    Text(value.formatted(.number.grouping(.never))).font(.system(size: 22, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(.black.opacity(0.8))
                        .padding(4).contentTransition(.numericText())
                }
            }
            .frame(width: 58, height: 58)
    }

    private func move(_ direction: Pearls.Direction) {
        var next = game
        guard next.slide(direction) else { return }
        previous = game
        next.spawn()
        let goal = !game.cells.contains(2048) && next.cells.contains(2048)
        withAnimation(.easeOut(duration: 0.13)) { game = next }
        if goal { pulse(.success) }
    }
}
