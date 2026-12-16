import AxolotlKit
import SwiftUI

public struct BattleshipNotchView: View {
    @ObservedObject public var session: BattleshipSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onBackToLibrary: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    @State private var hoveredEnemyCoord: GridCoord?

    private let sonarCyan = Color(red: 0.34, green: 0.82, blue: 0.98)
    private let oceanBg = Color(red: 0.04, green: 0.10, blue: 0.17)
    private let radarBg = Color(red: 0.03, green: 0.08, blue: 0.13)
    private let hitCoral = Color(red: 0.98, green: 0.44, blue: 0.36)
    private let sunkRed = Color(red: 0.86, green: 0.22, blue: 0.26)

    public init(
        session: BattleshipSession,
        catalog: LocalizationCatalog,
        palette: AxolotlPalette,
        onBackToLibrary: @escaping () -> Void,
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        self.session = session
        self.catalog = catalog
        self.palette = palette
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

    private func gridColumn(title: String, isEnemy: Bool) -> some View {
        let cellSize: CGFloat = 29
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(isEnemy ? sonarCyan : palette.muted)
                Spacer()
                if isEnemy && session.engine.phase == .playing {
                    Text(catalog.format("battleship_accuracy", session.engine.playerAccuracyPercent))
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.muted)
                }
            }
            .frame(width: cellSize * CGFloat(BattleshipEngine.gridSize))

            VStack(spacing: 1) {
                ForEach(0..<BattleshipEngine.gridSize, id: \.self) { row in
                    HStack(spacing: 1) {
                        ForEach(0..<BattleshipEngine.gridSize, id: \.self) { col in
                            let coord = GridCoord(row: row, col: col)
                            if isEnemy {
                                enemyCell(coord, size: cellSize)
                            } else {
                                playerCell(coord, size: cellSize)
                            }
                        }
                    }
                }
            }
            .padding(2)
            .background(isEnemy ? radarBg : oceanBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isEnemy ? sonarCyan.opacity(0.42) : palette.border, lineWidth: 1.1)
            )
            .opacity(isEnemy && session.engine.phase == .setup ? 0.42 : 1.0)
        }
    }

    private func playerCell(_ coord: GridCoord, size: CGFloat) -> some View {
        let ship = session.engine.playerShip(at: coord)
        let isSelected = ship != nil && ship?.id == session.selectedShipID && session.engine.phase == .setup
        let shot = session.engine.enemyShots.contains(coord)
        let hit = shot && ship != nil
        let sunk = ship?.isSunk(hits: session.engine.enemyHitsOnPlayer) ?? false

        return Button {
            session.tapPlayerCell(coord)
        } label: {
            ZStack {
                Rectangle()
                    .fill(cellFill(hasShip: ship != nil, isSelected: isSelected, hit: hit, sunk: sunk, isEnemy: false))

                if hit {
                    Image(systemName: sunk ? "flame.fill" : "burst.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                } else if shot {
                    Circle()
                        .fill(sonarCyan.opacity(0.45))
                        .frame(width: 6, height: 6)
                }
            }
            .frame(width: size - 1, height: size - 1)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(session.engine.phase != .setup)
    }

    private func enemyCell(_ coord: GridCoord, size: CGFloat) -> some View {
        let shot = session.engine.playerShots.contains(coord)
        let ship = session.engine.enemyShip(at: coord)
        let hit = shot && ship != nil
        let sunk = ship?.isSunk(hits: session.engine.playerHitsOnEnemy) ?? false
        let revealShip = sunk || session.engine.phase == .aiWon
        let isHovered = hoveredEnemyCoord == coord && !shot && session.engine.phase == .playing && session.engine.isPlayerTurn

        return Button {
            session.fireAtEnemy(coord, onPulse: onPulse)
        } label: {
            ZStack {
                Rectangle()
                    .fill(cellFill(hasShip: revealShip && ship != nil, isSelected: false, hit: hit, sunk: sunk, isEnemy: true))

                if isHovered {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(sonarCyan, lineWidth: 1.4)
                    Circle()
                        .fill(sonarCyan.opacity(0.35))
                        .frame(width: 7, height: 7)
                } else if hit {
                    Image(systemName: sunk ? "xmark" : "flame.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                } else if shot {
                    Circle()
                        .fill(Color.white.opacity(0.32))
                        .frame(width: 6, height: 6)
                }
            }
            .frame(width: size - 1, height: size - 1)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredEnemyCoord = coord
            } else if hoveredEnemyCoord == coord {
                hoveredEnemyCoord = nil
            }
        }
        .disabled(shot || session.engine.phase != .playing || !session.engine.isPlayerTurn || session.isAIFiring)
    }

    private func cellFill(hasShip: Bool, isSelected: Bool, hit: Bool, sunk: Bool, isEnemy: Bool) -> Color {
        if sunk { return sunkRed.opacity(0.88) }
        if hit { return hitCoral.opacity(0.85) }
        if isSelected { return sonarCyan.opacity(0.65) }
        if hasShip { return isEnemy ? Color.white.opacity(0.24) : Color(red: 0.25, green: 0.45, blue: 0.62) }
        return Color.white.opacity(isEnemy ? 0.045 : 0.06)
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
                // Enemy fleet hull indicator pills
                HStack(spacing: 5) {
                    let hits = session.engine.playerHitsOnEnemy
                    ForEach(session.engine.enemyShips) { ship in
                        let sunk = ship.isSunk(hits: hits)
                        HStack(spacing: 2) {
                            ForEach(0..<ship.length, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(sunk ? sunkRed.opacity(0.6) : sonarCyan.opacity(0.8))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 4)
                        .background(palette.elevated, in: Capsule())
                        .opacity(sunk ? 0.45 : 1.0)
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
