import AxolotlKit
import SwiftUI

public struct CheckersNotchView: View {
    @ObservedObject public var session: CheckersSession
    public let catalog: LocalizationCatalog
    public let palette: AxolotlPalette
    public let onBackToLibrary: () -> Void
    public let onPulse: (HaloPulseKind) -> Void

    @State private var hint: CheckersMove?
    private let lightSquare = Color(red: 0.87, green: 0.78, blue: 0.65)
    private let darkSquare = Color(red: 0.34, green: 0.22, blue: 0.15)
    private let gold = Color(red: 0.92, green: 0.72, blue: 0.34)

    public init(
        session: CheckersSession,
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

            HStack(alignment: .top, spacing: 14) {
                boardGrid
                sidePanel
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: session.engine) { hint = nil }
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

            Text(catalog.text("game_checkers_title"))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(palette.foreground)

            statusBadge

            Spacer()

            if session.canUndo {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        session.undo()
                    }
                } label: {
                    Label(catalog.text("checkers_undo"), systemImage: "arrow.uturn.backward")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(palette.elevated, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    session.newGame()
                }
                onPulse(.hover)
            } label: {
                Label(catalog.text("checkers_new_game"), systemImage: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(gold, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(session.side != nil).opacity(session.side == nil ? 1 : 0)
        }
    }

    private var statusBadge: some View {
        let text: String
        let tint: Color
        if let winner = session.engine.winner {
            if let side = session.side {
                text = catalog.text(winner == side ? "checkers_won_you" : "lan_lost")
            } else if session.mode == .localTwoPlayer {
                text = catalog.text(winner == .light ? "checkers_won_p1" : "checkers_won_p2")
            } else {
                text = catalog.text(winner == .light ? "checkers_won_you" : "checkers_won_ai")
            }
            tint = winner == .light ? Color(red: 0.42, green: 0.90, blue: 0.58) : Color(red: 0.98, green: 0.44, blue: 0.42)
        } else if let side = session.side {
            text = catalog.text(side == session.engine.currentTurn ? "checkers_turn_you" : "lan_wait")
            tint = gold
        } else if session.isAIThinking {
            text = catalog.text("checkers_turn_ai")
            tint = palette.secondaryAccent
        } else if session.mode == .localTwoPlayer {
            text = catalog.text(session.engine.currentTurn == .light ? "checkers_turn_p1" : "checkers_turn_p2")
            tint = gold
        } else {
            text = catalog.text("checkers_turn_you")
            tint = gold
        }

        return Text(text)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.16), in: Capsule())
    }

    private var boardGrid: some View {
        let tileSize: CGFloat = 39
        let validDests = session.validDestinationsForSelection
        let moves = session.engine.legalMoves()
        let mandatory = moves.contains(where: \.isCapture)
        let movableSources = Set(moves.map(\.from))

        return VStack(spacing: 0) {
            ForEach(0..<CheckersEngine.boardSize, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<CheckersEngine.boardSize, id: \.self) { col in
                        let coord = CheckersCoord(row: row, col: col)
                        let isDark = (row + col) % 2 == 1
                        let isSelected = session.selectedCoord == coord
                        let isDest = validDests.contains(coord)
                        let isLast = session.engine.lastMove?.from == coord || session.engine.lastMove?.to == coord
                        let piece = session.engine.board[row][col]
                        let isMovable = movableSources.contains(coord) && !session.isAIThinking

                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.8)) {
                                session.tapSquare(coord, onPulse: onPulse)
                            }
                        } label: {
                            ZStack {
                                Rectangle()
                                    .fill(isDark ? darkSquare : lightSquare)

                                if isLast {
                                    Rectangle()
                                        .fill(gold.opacity(0.24))
                                }

                                if hint?.to == coord || hint?.from == coord {
                                    Circle().strokeBorder(palette.secondaryAccent, lineWidth: 3)
                                } else if isSelected {
                                    Rectangle()
                                        .stroke(gold, lineWidth: 2.2)
                                }

                                if isDest {
                                    Circle()
                                        .fill(gold.opacity(0.75))
                                        .frame(width: 12, height: 12)
                                        .shadow(color: gold.opacity(0.6), radius: 4)
                                }

                                if let piece {
                                    pieceView(piece, highlight: isSelected || (isMovable && mandatory))
                                }
                            }
                            .frame(width: tileSize, height: tileSize)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(gold.opacity(0.45), lineWidth: 1.4)
        )
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
    }

    private func pieceView(_ piece: CheckersPiece, highlight: Bool) -> some View {
        let isLight = piece.color == .light
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: isLight
                            ? [Color(red: 0.98, green: 0.94, blue: 0.86), Color(red: 0.82, green: 0.72, blue: 0.56)]
                            : [Color(red: 0.28, green: 0.24, blue: 0.26), Color(red: 0.10, green: 0.08, blue: 0.10)],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: 18
                    )
                )
                .frame(width: 28, height: 28)
                .overlay(
                    Circle()
                        .stroke(
                            highlight ? gold : (isLight ? Color.white.opacity(0.6) : gold.opacity(0.48)),
                            lineWidth: highlight ? 2.0 : 1.1
                        )
                )
                .shadow(color: .black.opacity(0.5), radius: 2, y: 2)

            Circle().stroke(isLight ? .brown.opacity(0.55) : gold.opacity(0.5), lineWidth: 1)
                .frame(width: 20, height: 20)
            if piece.isKing {
                Image(systemName: "crown.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isLight ? Color(red: 0.62, green: 0.40, blue: 0.12) : gold)
            }
        }
    }

    private var sidePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                if let side = session.side {
                    Label(catalog.text(side == .light ? "lan_light" : "lan_dark"), systemImage: "person.fill")
                        .foregroundStyle(gold).font(.caption)
                }
                ForEach(session.side == nil ? CheckersMode.allCases : []) { mode in
                    let active = session.mode == mode
                    Button {
                        session.selectMode(mode)
                    } label: {
                        HStack {
                            Text(catalog.text(mode.titleKey))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                            Spacer()
                            if active {
                                Circle().fill(.black).frame(width: 5, height: 5)
                            }
                        }
                        .foregroundStyle(active ? .black : palette.foreground.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(active ? gold : palette.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                statTile(title: catalog.text("checkers_captured_you"), value: "\(session.side == .dark ? session.engine.capturedByDark : session.engine.capturedByLight)", tint: gold)
                statTile(title: catalog.text("checkers_captured_opp"), value: "\(session.side == .dark ? session.engine.capturedByLight : session.engine.capturedByDark)", tint: palette.accent)
            }

            if session.engine.forcedJumpFrom != nil {
                alertChip(catalog.text("checkers_multi_jump"), icon: "bolt.fill", tint: gold)
            } else if session.engine.hasMandatoryCapture && session.engine.winner == nil && !session.isAIThinking {
                alertChip(catalog.text("checkers_mandatory_capture"), icon: "scope", tint: palette.accent)
            }

            Spacer(minLength: 0)

            if session.engine.winner == nil && session.side == nil {
                Button {
                    let snapshot = session.engine
                    Task {
                        let move = await Task.detached {
                            CheckersAI.bestMove(in: snapshot, depth: 3)
                        }.value
                        if session.engine == snapshot && !session.isAIThinking {
                            hint = move
                            session.selectedCoord = move?.from
                        }
                    }
                } label: {
                    Label(catalog.text("checkers_hint"), systemImage: "lightbulb")
                }
                .buttonStyle(.plain)
                .disabled(session.isAIThinking)
                .foregroundStyle(palette.secondaryAccent)
                .font(.system(size: 11, weight: .medium))
            }
            if let move = session.engine.lastMove {
                HStack {
                    Text(catalog.format("checkers_move", session.engine.moveCount))
                    Spacer()
                    Text(move.from.notation + (move.isCapture ? " × " : " → ") + move.to.notation)
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(gold)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func statTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.muted)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func alertChip(_ text: String, icon: String, tint: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
