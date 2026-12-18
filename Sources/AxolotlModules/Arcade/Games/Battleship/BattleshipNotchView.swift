import AxolotlKit
import SwiftUI

private enum BattleshipColors {
    static let sonarCyan = Color(red: 0.34, green: 0.82, blue: 0.98)
    static let oceanBg = Color(red: 0.04, green: 0.10, blue: 0.17)
    static let radarBg = Color(red: 0.03, green: 0.08, blue: 0.13)
    static let hitCoral = Color(red: 0.98, green: 0.44, blue: 0.36)
    static let sunkRed = Color(red: 0.86, green: 0.22, blue: 0.26)
    static let amber = Color(red: 1.0, green: 0.76, blue: 0.38)
    static let hullDetail = Color(red: 0.90, green: 0.95, blue: 0.99)
}

public struct BattleshipNotchView: View {
    @ObservedObject public var session: BattleshipSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    @Binding public var soundEnabled: Bool
    public let onBackToLibrary: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    @State private var hoveredEnemyCoord: GridCoord?

    private let sonarCyan = BattleshipColors.sonarCyan
    private let oceanBg = BattleshipColors.oceanBg
    private let radarBg = BattleshipColors.radarBg
    private let hitCoral = BattleshipColors.hitCoral
    private let sunkRed = BattleshipColors.sunkRed
    private let amber = BattleshipColors.amber

    private let cellPitch: CGFloat = 29
    private let cellGap: CGFloat = 1
    private let boardPad: CGFloat = 2

    private var cellSize: CGFloat { cellPitch - cellGap }
    private var boardInner: CGFloat { cellPitch * CGFloat(BattleshipEngine.gridSize) - cellGap }
    private var boardOuter: CGFloat { boardInner + boardPad * 2 }

    public init(
        session: BattleshipSession,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        soundEnabled: Binding<Bool>,
        onBackToLibrary: @escaping () -> Void,
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        self.session = session
        self.catalog = catalog
        self.palette = palette
        self._soundEnabled = soundEnabled
        self.onBackToLibrary = onBackToLibrary
        self.onPulse = onPulse
    }

    public var body: some View {
        VStack(spacing: 10) {
            headerBar

            HStack(spacing: 20) {
                gridColumn(title: catalog.text("battleship_your_fleet"), isEnemy: false)
                gridColumn(title: catalog.text("battleship_enemy_radar"), isEnemy: true)
            }
            .frame(maxWidth: .infinity)

            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Button(action: onBackToLibrary) {
                Label(catalog.text("arcade_back"), systemImage: "chevron.left")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(palette.elevated, in: Capsule())
            }
            .buttonStyle(.plain)

            Text(catalog.text("game_battleship_title"))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(palette.foreground)

            statusPill

            Spacer()

            if session.engine.phase == .playing {
                Text(catalog.format("battleship_ships_left", session.engine.enemyShipsRemaining))
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(sonarCyan)
            }

            Button {
                soundEnabled.toggle()
            } label: {
                Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(soundEnabled ? palette.foreground.opacity(0.9) : palette.muted)
                    .frame(width: 24, height: 24)
                    .background(palette.elevated, in: Circle())
            }
            .buttonStyle(.plain)
            .help(catalog.text(soundEnabled ? "battleship_sound_on" : "battleship_sound_off"))

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    session.newGame()
                }
                onPulse(.hover)
            } label: {
                Label(catalog.text("battleship_new_game"), systemImage: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(sonarCyan, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var statusPill: some View {
        let (text, tint): (String, Color) = switch session.engine.phase {
        case .setup:
            (catalog.text("battleship_phase_setup"), sonarCyan)
        case .playerWon:
            (catalog.text("battleship_won"), Color(red: 0.42, green: 0.90, blue: 0.58))
        case .aiWon:
            (catalog.text("battleship_lost"), hitCoral)
        case .playing:
            if session.isAIFiring {
                (catalog.text("battleship_turn_ai"), palette.muted)
            } else if let outcome = session.engine.lastOutcome {
                switch outcome {
                case .sunk: (catalog.text("battleship_sunk"), Color(red: 0.42, green: 0.90, blue: 0.58))
                case .hit: (catalog.text("battleship_hit"), hitCoral)
                case .miss: (catalog.text("battleship_turn_you"), sonarCyan)
                }
            } else {
                (catalog.text("battleship_turn_you"), sonarCyan)
            }
        }

        return Text(text)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.16), in: Capsule())
    }

    private var canFireAtEnemy: Bool {
        session.engine.phase == .playing
            && session.engine.isPlayerTurn
            && !session.isAIFiring
    }

    private func gridColumn(title: String, isEnemy: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(title.uppercased())
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(isEnemy ? sonarCyan : palette.muted)
                Spacer(minLength: 2)
                if isEnemy {
                    if session.engine.phase == .playing {
                        Text(catalog.format("battleship_accuracy", session.engine.playerAccuracyPercent))
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.muted)
                    }
                } else {
                    enemyShotChip
                }
            }
            .frame(width: boardOuter)

            ZStack(alignment: .topLeading) {
                VStack(spacing: cellGap) {
                    ForEach(0..<BattleshipEngine.gridSize, id: \.self) { row in
                        HStack(spacing: cellGap) {
                            ForEach(0..<BattleshipEngine.gridSize, id: \.self) { col in
                                cellButton(GridCoord(row: row, col: col), isEnemy: isEnemy)
                            }
                        }
                    }
                }

                shipLayer(isEnemy: isEnemy)
                    .frame(width: boardInner, height: boardInner)
                    .allowsHitTesting(false)

                markerLayer(isEnemy: isEnemy)
                    .frame(width: boardInner, height: boardInner)
                    .allowsHitTesting(false)

                if isEnemy {
                    if let coord = session.engine.lastShotCoord,
                       session.engine.playerShots.contains(coord),
                       session.engine.phase == .playing {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(sonarCyan.opacity(0.8), lineWidth: 1.1)
                            .frame(width: cellSize + 1, height: cellSize + 1)
                            .offset(
                                x: cellCenter(for: coord).x - (cellSize + 1) / 2,
                                y: cellCenter(for: coord).y - (cellSize + 1) / 2
                            )
                            .allowsHitTesting(false)
                    }
                } else if let coord = session.engine.lastEnemyShotCoord,
                          let outcome = session.engine.lastEnemyOutcome {
                    EnemyShotPulseRing(color: pulseColor(for: outcome))
                        .id("\(coord.row)-\(coord.col)-\(session.engine.enemyShots.count)")
                        .frame(width: cellSize + 2, height: cellSize + 2)
                        .offset(
                            x: cellCenter(for: coord).x - (cellSize + 2) / 2,
                            y: cellCenter(for: coord).y - (cellSize + 2) / 2
                        )
                        .allowsHitTesting(false)
                }
            }
            .padding(boardPad)
            .background(isEnemy ? radarBg : oceanBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isEnemy ? sonarCyan.opacity(0.42) : palette.border, lineWidth: 1.1)
            )
            .opacity(isEnemy && session.engine.phase == .setup ? 0.42 : 1.0)
        }
    }

    @ViewBuilder
    private var enemyShotChip: some View {
        if let coord = session.engine.lastEnemyShotCoord,
           let outcome = session.engine.lastEnemyOutcome,
           session.engine.phase == .playing || session.engine.phase == .aiWon {
            let tint = pulseColor(for: outcome)
            let text: String = switch outcome {
            case .miss: catalog.format("battleship_enemy_shot_miss", coord.notation)
            case .hit: catalog.format("battleship_enemy_shot_hit", coord.notation)
            case .sunk: catalog.format("battleship_enemy_shot_sunk", coord.notation)
            }
            HStack(spacing: 4) {
                Circle()
                    .fill(tint)
                    .frame(width: 5, height: 5)
                Text(text)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: Capsule())
        }
    }

    private func pulseColor(for outcome: ShotOutcome) -> Color {
        switch outcome {
        case .miss: amber
        case .hit: hitCoral
        case .sunk: sunkRed
        }
    }

    private func cellCenter(for coord: GridCoord) -> CGPoint {
        CGPoint(
            x: CGFloat(coord.col) * cellPitch + cellSize / 2,
            y: CGFloat(coord.row) * cellPitch + cellSize / 2
        )
    }

    private func cellButton(_ coord: GridCoord, isEnemy: Bool) -> some View {
        let ship = isEnemy ? session.engine.enemyShip(at: coord) : session.engine.playerShip(at: coord)
        let shot = isEnemy
            ? session.engine.playerShots.contains(coord)
            : session.engine.enemyShots.contains(coord)
        let ownShipSelected = !isEnemy
            && session.engine.phase == .setup
            && ship != nil
            && ship?.id == session.selectedShipID
        let isHovered = isEnemy && hoveredEnemyCoord == coord && canFireAtEnemy && !shot

        return Button {
            if isEnemy {
                hoveredEnemyCoord = nil
                session.fireAtEnemy(coord, soundEnabled: soundEnabled, onPulse: onPulse)
            } else {
                session.tapPlayerCell(coord)
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(cellFill(coord: coord, isEnemy: isEnemy, shot: shot, ownShipSelected: ownShipSelected))

                if isHovered {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(sonarCyan, lineWidth: 1.3)
                    Image(systemName: "scope")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(sonarCyan.opacity(0.9))
                } else if ownShipSelected {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(sonarCyan.opacity(0.55), lineWidth: 1.0)
                }
            }
            .frame(width: cellSize, height: cellSize)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            guard isEnemy else { return }
            if hovering && canFireAtEnemy && !session.engine.playerShots.contains(coord) {
                hoveredEnemyCoord = coord
            } else if hoveredEnemyCoord == coord {
                hoveredEnemyCoord = nil
            }
        }
        .disabled(
            isEnemy
                ? (shot || !canFireAtEnemy)
                : session.engine.phase != .setup
        )
    }

    private func cellFill(coord: GridCoord, isEnemy: Bool, shot: Bool, ownShipSelected: Bool) -> Color {
        if ownShipSelected {
            return sonarCyan.opacity(0.20)
        }
        let base: Double = isEnemy ? 0.045 : 0.06
        let alternating = (coord.row + coord.col) % 2 == 0 ? base : base * 0.55
        if shot {
            let hit = isEnemy
                ? session.engine.playerHitsOnEnemy.contains(coord)
                : session.engine.enemyHitsOnPlayer.contains(coord)
            if hit {
                return hitCoral.opacity(isEnemy ? 0.20 : 0.24)
            }
            return isEnemy ? Color.white.opacity(0.03) : amber.opacity(0.09)
        }
        return Color.white.opacity(alternating)
    }

    private func shipLayer(isEnemy: Bool) -> some View {
        let hits = isEnemy ? session.engine.playerHitsOnEnemy : session.engine.enemyHitsOnPlayer
        let revealAll = session.engine.phase == .aiWon
        let ships: [NavalShip] = isEnemy
            ? session.engine.enemyShips.filter { revealAll || $0.isSunk(hits: hits) }
            : session.engine.playerShips
        let selectedID: String? = isEnemy || session.engine.phase != .setup ? nil : session.selectedShipID
        return BattleshipShipCanvas(
            ships: ships,
            hits: hits,
            boardSize: boardInner,
            isEnemyReveal: isEnemy,
            selectedShipID: selectedID
        )
    }

    private func markerLayer(isEnemy: Bool) -> some View {
        let shots = isEnemy ? session.engine.playerShots : session.engine.enemyShots
        let hits = isEnemy ? session.engine.playerHitsOnEnemy : session.engine.enemyHitsOnPlayer
        var sunkCells = Set<GridCoord>()
        if isEnemy {
            for ship in session.engine.enemyShips where ship.isSunk(hits: hits) {
                sunkCells.formUnion(ship.cells)
            }
        } else {
            for ship in session.engine.playerShips where ship.isSunk(hits: hits) {
                sunkCells.formUnion(ship.cells)
            }
        }
        return BattleshipMarkerCanvas(
            shots: shots,
            hits: hits,
            sunkCells: sunkCells,
            boardSize: boardInner,
            isEnemyBoard: isEnemy
        )
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            if session.engine.phase == .setup {
                Text(catalog.text("battleship_setup_hint"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                Spacer()
                Button {
                    session.rotateSelectedShip()
                } label: {
                    Label(catalog.text("battleship_rotate"), systemImage: "rotate.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    session.randomizeFleet()
                } label: {
                    Label(catalog.text("battleship_randomize"), systemImage: "shuffle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        session.startBattle()
                    }
                    onPulse(.switchCategory)
                } label: {
                    Label(catalog.text("battleship_start"), systemImage: "scope")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(sonarCyan, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 5) {
                    let hits = session.engine.playerHitsOnEnemy
                    ForEach(session.engine.enemyShips) { ship in
                        let sunk = ship.isSunk(hits: hits)
                        BattleshipShipGlyph(shipID: ship.id, length: ship.length, sunk: sunk)
                            .frame(width: 10 + CGFloat(ship.length) * 4, height: 9)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 4)
                            .background(palette.elevated, in: Capsule())
                            .opacity(sunk ? 0.55 : 1.0)
                            .help(catalog.text("battleship_ship_\(ship.id)"))
                    }
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "wifi")
                        .font(.system(size: 9))
                        .foregroundStyle(sonarCyan)
                    Text(catalog.text("battleship_lan_ready"))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.muted)
                }
            }
        }
    }
}

private struct HullFrame {
    let ship: NavalShip
    let start: CGFloat
    let length: CGFloat
    let mid: CGFloat
    let half: CGFloat
    let horizontal: Bool

    var bow: CGFloat { min(11, length * 0.28) }

    func point(t: CGFloat, s: CGFloat) -> CGPoint {
        if horizontal {
            return CGPoint(x: start + t, y: mid + s)
        }
        return CGPoint(x: mid + s, y: start + t)
    }

    func rect(t0: CGFloat, t1: CGFloat, s0: CGFloat, s1: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(t: t0, s: s0))
        path.addLine(to: point(t: t1, s: s0))
        path.addLine(to: point(t: t1, s: s1))
        path.addLine(to: point(t: t0, s: s1))
        path.closeSubpath()
        return path
    }

    func circle(t: CGFloat, s: CGFloat, radius: CGFloat) -> Path {
        let center = point(t: t, s: s)
        return Path(ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
    }
}

private struct BattleshipShipCanvas: View {
    let ships: [NavalShip]
    let hits: Set<GridCoord>
    let boardSize: CGFloat
    let isEnemyReveal: Bool
    let selectedShipID: String?

    private var pitch: CGFloat { (boardSize + 1) / CGFloat(BattleshipEngine.gridSize) }

    var body: some View {
        Canvas { context, _ in
            for ship in ships {
                let sunk = ship.isSunk(hits: hits)
                let selected = ship.id == selectedShipID
                let frame = hullFrame(for: ship)
                let path = hullPath(frame)

                let fillColors: [Color]
                if sunk {
                    fillColors = [
                        Color(red: 0.44, green: 0.19, blue: 0.21),
                        Color(red: 0.22, green: 0.10, blue: 0.12)
                    ]
                } else if selected {
                    fillColors = [
                        Color(red: 0.44, green: 0.80, blue: 0.99),
                        Color(red: 0.20, green: 0.48, blue: 0.68)
                    ]
                } else if ship.id == "submarine" {
                    fillColors = [
                        Color(red: 0.28, green: 0.35, blue: 0.42),
                        Color(red: 0.13, green: 0.19, blue: 0.25)
                    ]
                } else if isEnemyReveal {
                    fillColors = [
                        Color(red: 0.42, green: 0.30, blue: 0.32),
                        Color(red: 0.22, green: 0.14, blue: 0.16)
                    ]
                } else {
                    fillColors = [
                        Color(red: 0.36, green: 0.54, blue: 0.70),
                        Color(red: 0.20, green: 0.34, blue: 0.50)
                    ]
                }

                if selected {
                    context.stroke(
                        path,
                        with: .color(BattleshipColors.sonarCyan.opacity(0.35)),
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                    )
                }
                context.fill(
                    path,
                    with: .linearGradient(
                        Gradient(colors: fillColors),
                        startPoint: .zero,
                        endPoint: CGPoint(x: boardSize, y: boardSize)
                    )
                )
                let strokeColor: Color = selected
                    ? Color(red: 0.62, green: 0.92, blue: 1.0)
                    : (sunk ? BattleshipColors.sunkRed.opacity(0.65) : BattleshipColors.hullDetail.opacity(0.55))
                context.stroke(path, with: .color(strokeColor), lineWidth: selected ? 1.5 : 0.9)

                drawDetails(in: &context, frame: frame, sunk: sunk)
            }
        }
    }

    private func hullFrame(for ship: NavalShip) -> HullFrame {
        let span = pitch - 1
        let thickness: CGFloat = ship.id == "submarine" ? pitch - 10 : pitch - 11
        let endInset: CGFloat = ship.id == "submarine" ? 2.0 : 2.5
        let x0 = CGFloat(ship.origin.col) * pitch
        let y0 = CGFloat(ship.origin.row) * pitch
        switch ship.orientation {
        case .horizontal:
            let start = x0 + endInset
            let end = x0 + CGFloat(ship.length) * pitch - 1 - endInset
            return HullFrame(
                ship: ship,
                start: start,
                length: end - start,
                mid: y0 + span / 2,
                half: thickness / 2,
                horizontal: true
            )
        case .vertical:
            let start = y0 + endInset
            let end = y0 + CGFloat(ship.length) * pitch - 1 - endInset
            return HullFrame(
                ship: ship,
                start: start,
                length: end - start,
                mid: x0 + span / 2,
                half: thickness / 2,
                horizontal: false
            )
        }
    }

    private func hullPath(_ frame: HullFrame) -> Path {
        var path = Path()
        let length = frame.length
        let half = frame.half
        if frame.ship.id == "submarine" {
            let cap = min(half, length * 0.32)
            path.move(to: frame.point(t: cap, s: -half))
            path.addLine(to: frame.point(t: length - cap, s: -half))
            path.addQuadCurve(to: frame.point(t: length, s: 0), control: frame.point(t: length, s: -half))
            path.addQuadCurve(to: frame.point(t: length - cap, s: half), control: frame.point(t: length, s: half))
            path.addLine(to: frame.point(t: cap, s: half))
            path.addQuadCurve(to: frame.point(t: 0, s: 0), control: frame.point(t: 0, s: half))
            path.addQuadCurve(to: frame.point(t: cap, s: -half), control: frame.point(t: 0, s: -half))
            path.closeSubpath()
            return path
        }
        let sternRadius = min(half * 0.8, 4.5)
        let bow = frame.bow
        path.move(to: frame.point(t: 0, s: -half + sternRadius))
        path.addQuadCurve(to: frame.point(t: sternRadius, s: -half), control: frame.point(t: 0, s: -half))
        path.addLine(to: frame.point(t: length - bow, s: -half))
        path.addCurve(
            to: frame.point(t: length, s: 0),
            control1: frame.point(t: length - bow * 0.35, s: -half),
            control2: frame.point(t: length, s: -half * 0.65)
        )
        path.addCurve(
            to: frame.point(t: length - bow, s: half),
            control1: frame.point(t: length, s: half * 0.65),
            control2: frame.point(t: length - bow * 0.35, s: half)
        )
        path.addLine(to: frame.point(t: sternRadius, s: half))
        path.addQuadCurve(to: frame.point(t: 0, s: half - sternRadius), control: frame.point(t: 0, s: half))
        path.addLine(to: frame.point(t: 0, s: -half + sternRadius))
        path.closeSubpath()
        return path
    }

    private func drawDetails(in context: inout GraphicsContext, frame: HullFrame, sunk: Bool) {
        let detail = BattleshipColors.hullDetail
        let baseOpacity: Double = sunk ? 0.20 : 0.62
        let length = frame.length
        let half = frame.half
        let shipID = frame.ship.id

        switch shipID {
        case "carrier":
            let deck = frame.rect(t0: 5, t1: length - frame.bow - 3, s0: -half + 4, s1: half - 4)
            context.fill(deck, with: .color(detail.opacity(baseOpacity * 0.45)))
            context.stroke(deck, with: .color(detail.opacity(baseOpacity * 0.75)), lineWidth: 0.7)
            var centerLine = Path()
            centerLine.move(to: frame.point(t: 8, s: 0))
            centerLine.addLine(to: frame.point(t: length - frame.bow - 6, s: 0))
            context.stroke(
                centerLine,
                with: .color(detail.opacity(baseOpacity)),
                style: StrokeStyle(lineWidth: 1, dash: [3.2, 2.4])
            )
            let islandT = length * 0.30
            let island = frame.rect(t0: islandT - 4, t1: islandT + 3, s0: -half + 1.5, s1: -half + 6.5)
            context.fill(island, with: .color(detail.opacity(baseOpacity * 0.95)))
        case "cruiser":
            context.fill(frame.circle(t: 8.5, s: 0, radius: 2.5), with: .color(detail.opacity(baseOpacity * 0.95)))
            context.fill(frame.circle(t: length - 10, s: 0, radius: 2.5), with: .color(detail.opacity(baseOpacity * 0.95)))
            let bridge = frame.rect(t0: length * 0.5 - 4, t1: length * 0.5 + 4, s0: -4.5, s1: 4.5)
            context.fill(bridge, with: .color(detail.opacity(baseOpacity * 0.5)))
        case "destroyer":
            context.fill(frame.circle(t: 8, s: 0, radius: 2.3), with: .color(detail.opacity(baseOpacity * 0.95)))
            let bridge = frame.rect(t0: length * 0.56 - 4, t1: length * 0.56 + 3.5, s0: -4.5, s1: 4.5)
            context.fill(bridge, with: .color(detail.opacity(baseOpacity * 0.5)))
            context.fill(frame.circle(t: length - 9, s: 0, radius: 1.8), with: .color(detail.opacity(baseOpacity * 0.7)))
        case "submarine":
            var spine = Path()
            spine.move(to: frame.point(t: 7, s: 0))
            spine.addLine(to: frame.point(t: length - 7, s: 0))
            context.stroke(
                spine,
                with: .color(detail.opacity(baseOpacity * 0.45)),
                style: StrokeStyle(lineWidth: 0.8, dash: [2.5, 2.5])
            )
            var planes = Path()
            planes.move(to: frame.point(t: length * 0.24, s: -half + 2))
            planes.addLine(to: frame.point(t: length * 0.24, s: half - 2))
            context.stroke(planes, with: .color(detail.opacity(baseOpacity * 0.55)), lineWidth: 1.2)
            let tower = frame.rect(t0: length * 0.5 - 5.5, t1: length * 0.5 + 5.5, s0: -5.2, s1: 5.2)
            context.fill(tower, with: .color(Color(red: 0.09, green: 0.16, blue: 0.24).opacity(0.92)))
            context.stroke(tower, with: .color(detail.opacity(baseOpacity * 0.85)), lineWidth: 0.8)
            context.fill(frame.circle(t: length * 0.5 + 1.2, s: 0, radius: 1.9), with: .color(detail.opacity(baseOpacity * 0.9)))
        default:
            let wheelhouse = frame.rect(t0: length * 0.5 - 4, t1: length * 0.5 + 4, s0: -4, s1: 4)
            context.fill(wheelhouse, with: .color(detail.opacity(baseOpacity * 0.6)))
            context.fill(frame.circle(t: length - 7, s: 0, radius: 1.6), with: .color(detail.opacity(baseOpacity * 0.8)))
        }
    }
}

private struct BattleshipMarkerCanvas: View {
    let shots: Set<GridCoord>
    let hits: Set<GridCoord>
    let sunkCells: Set<GridCoord>
    let boardSize: CGFloat
    let isEnemyBoard: Bool

    private var pitch: CGFloat { (boardSize + 1) / CGFloat(BattleshipEngine.gridSize) }
    private var span: CGFloat { pitch - 1 }

    var body: some View {
        Canvas { context, _ in
            for shot in shots {
                let x = CGFloat(shot.col) * pitch + span / 2
                let y = CGFloat(shot.row) * pitch + span / 2
                if hits.contains(shot) {
                    let sunk = sunkCells.contains(shot)
                    let glow = Path(ellipseIn: CGRect(x: x - 7.5, y: y - 7.5, width: 15, height: 15))
                    context.fill(glow, with: .color(BattleshipColors.hitCoral.opacity(sunk ? 0.32 : 0.55)))

                    var rays = Path()
                    let rayCount = 8
                    for index in 0..<rayCount {
                        let angle = Double(index) * (.pi * 2 / Double(rayCount)) + (sunk ? 0.2 : 0)
                        let outer: CGFloat = sunk ? 9.2 : 8.2
                        let inner: CGFloat = 2.2
                        let dx = CGFloat(cos(angle))
                        let dy = CGFloat(sin(angle))
                        rays.move(to: CGPoint(x: x + dx * inner, y: y + dy * inner))
                        rays.addLine(to: CGPoint(x: x + dx * outer, y: y + dy * outer))
                    }
                    context.stroke(
                        rays,
                        with: .color(Color.white.opacity(sunk ? 0.95 : 0.88)),
                        style: StrokeStyle(lineWidth: sunk ? 1.6 : 1.25, lineCap: .round)
                    )

                    let core = Path(ellipseIn: CGRect(x: x - 3.4, y: y - 3.4, width: 6.8, height: 6.8))
                    context.fill(
                        core,
                        with: .color(sunk ? BattleshipColors.sunkRed.opacity(0.95) : Color(red: 1.0, green: 0.87, blue: 0.62))
                    )

                    if sunk {
                        let ring = Path(ellipseIn: CGRect(x: x - 10.5, y: y - 10.5, width: 21, height: 21))
                        context.stroke(ring, with: .color(BattleshipColors.sunkRed.opacity(0.85)), lineWidth: 1.4)
                    }
                } else {
                    let tint: Color = isEnemyBoard
                        ? BattleshipColors.sonarCyan.opacity(0.55)
                        : BattleshipColors.amber.opacity(0.80)
                    let ring = Path(ellipseIn: CGRect(x: x - 4.6, y: y - 4.6, width: 9.2, height: 9.2))
                    context.stroke(ring, with: .color(tint), lineWidth: 1.3)
                    let dot = Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
                    context.fill(dot, with: .color(tint.opacity(0.9)))
                }
            }
        }
    }
}

private struct EnemyShotPulseRing: View {
    let color: Color
    @State private var animate = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(color.opacity(0.9), lineWidth: 1.6)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(color, lineWidth: 1.4)
                .scaleEffect(animate ? 1.65 : 1.0)
                .opacity(animate ? 0.0 : 0.9)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.85).repeatCount(2, autoreverses: false)) {
                animate = true
            }
        }
    }
}

private struct BattleshipShipGlyph: View {
    let shipID: String
    let length: Int
    let sunk: Bool

    var body: some View {
        Canvas { context, size in
            let thickness = size.height
            let cornerRadius: CGFloat = shipID == "submarine" ? thickness / 2 : thickness * 0.35
            let hull = Path(
                roundedRect: CGRect(origin: .zero, size: size),
                cornerRadius: cornerRadius
            )
            let fill = sunk
                ? BattleshipColors.sunkRed.opacity(0.75)
                : BattleshipColors.sonarCyan
            context.fill(hull, with: .color(fill))
            if !sunk {
                if shipID == "submarine" {
                    let tower = Path(ellipseIn: CGRect(
                        x: size.width * 0.5 - 1.6,
                        y: size.height * 0.5 - 1.6,
                        width: 3.2,
                        height: 3.2
                    ))
                    context.fill(tower, with: .color(Color(red: 0.09, green: 0.16, blue: 0.24)))
                } else {
                    let bridge = Path(roundedRect: CGRect(
                        x: size.width * 0.42,
                        y: 1.2,
                        width: max(3, size.width * 0.18),
                        height: max(2, size.height - 2.4)
                    ), cornerRadius: 1)
                    context.fill(bridge, with: .color(Color.white.opacity(0.55)))
                }
            }
        }
        .overlay {
            if sunk {
                Rectangle()
                    .fill(Color.white.opacity(0.55))
                    .frame(height: 1)
                    .rotationEffect(.degrees(-16))
            }
        }
    }
}
