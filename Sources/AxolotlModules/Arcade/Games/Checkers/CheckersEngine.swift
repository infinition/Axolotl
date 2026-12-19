import AppKit
import AxolotlKit
import Foundation

public enum CheckersColor: String, Codable, Sendable, Equatable {
    case light
    case dark

    public var opponent: CheckersColor { self == .light ? .dark : .light }
    public var forwardRowDelta: Int { self == .light ? -1 : 1 }
    public var promotionRow: Int { self == .light ? 0 : 7 }
}

public struct CheckersPiece: Codable, Equatable, Sendable {
    public let color: CheckersColor
    public var isKing: Bool

    public init(color: CheckersColor, isKing: Bool = false) {
        self.color = color
        self.isKing = isKing
    }
}

public struct CheckersCoord: Codable, Hashable, Sendable {
    public let row: Int
    public let col: Int

    public var notation: String {
        guard (0..<8).contains(col), (0..<8).contains(row) else { return "" }
        return "\(Array("ABCDEFGH")[col])\(8 - row)"
    }

    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }
}

public struct CheckersMove: Codable, Equatable, Hashable, Sendable {
    public let from: CheckersCoord
    public let to: CheckersCoord
    public let captured: CheckersCoord?

    public init(from: CheckersCoord, to: CheckersCoord, captured: CheckersCoord? = nil) {
        self.from = from
        self.to = to
        self.captured = captured
    }

    public var isCapture: Bool { captured != nil }

    public func toTurnEnvelope(matchID: UUID, senderID: String, sequence: Int) throws -> TurnEnvelope {
        let data = try JSONEncoder().encode(self)
        return TurnEnvelope(gameID: "checkers", matchID: matchID, senderID: senderID, sequence: sequence, payload: data)
    }

    public static func fromTurnEnvelope(_ envelope: TurnEnvelope) throws -> CheckersMove {
        try JSONDecoder().decode(CheckersMove.self, from: envelope.payload)
    }
}

public enum CheckersMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case casualAI
    case tacticalAI
    case localTwoPlayer

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .casualAI: "checkers_mode_casual"
        case .tacticalAI: "checkers_mode_tactical"
        case .localTwoPlayer: "checkers_mode_local"
        }
    }

    public var searchDepth: Int {
        switch self {
        case .casualAI: 2
        case .tacticalAI: 4
        case .localTwoPlayer: 0
        }
    }
}

public struct CheckersEngine: Codable, Equatable, Sendable {
    public static let boardSize = 8

    public var board: [[CheckersPiece?]]
    public var currentTurn: CheckersColor
    public var forcedJumpFrom: CheckersCoord?
    public var winner: CheckersColor?
    public var capturedByLight: Int
    public var capturedByDark: Int
    public var moveCount: Int
    public var lastMove: CheckersMove?

    public init() {
        var grid = Array(repeating: Array<CheckersPiece?>(repeating: nil, count: Self.boardSize), count: Self.boardSize)
        for row in 0..<3 {
            for col in 0..<Self.boardSize where (row + col) % 2 == 1 {
                grid[row][col] = CheckersPiece(color: .dark)
            }
        }
        for row in 5..<8 {
            for col in 0..<Self.boardSize where (row + col) % 2 == 1 {
                grid[row][col] = CheckersPiece(color: .light)
            }
        }
        self.board = grid
        self.currentTurn = .light
        self.forcedJumpFrom = nil
        self.winner = nil
        self.capturedByLight = 0
        self.capturedByDark = 0
        self.moveCount = 0
        self.lastMove = nil
    }

    public init(
        board: [[CheckersPiece?]],
        currentTurn: CheckersColor = .light,
        forcedJumpFrom: CheckersCoord? = nil
    ) {
        self.board = board
        self.currentTurn = currentTurn
        self.forcedJumpFrom = forcedJumpFrom
        self.winner = nil
        self.capturedByLight = 0
        self.capturedByDark = 0
        self.moveCount = 0
        self.lastMove = nil
    }

    public func piece(at coord: CheckersCoord) -> CheckersPiece? {
        guard isValid(coord) else { return nil }
        return board[coord.row][coord.col]
    }

    public func isValid(_ coord: CheckersCoord) -> Bool {
        coord.row >= 0 && coord.row < Self.boardSize && coord.col >= 0 && coord.col < Self.boardSize
    }

    public func legalMoves() -> [CheckersMove] {
        guard winner == nil else { return [] }

        if let forced = forcedJumpFrom {
            return captureMoves(from: forced)
        }

        var captures: [CheckersMove] = []
        var quiets: [CheckersMove] = []

        for row in 0..<Self.boardSize {
            for col in 0..<Self.boardSize {
                let coord = CheckersCoord(row: row, col: col)
                guard let piece = board[row][col], piece.color == currentTurn else { continue }
                captures.append(contentsOf: captureMoves(from: coord))
                if captures.isEmpty {
                    quiets.append(contentsOf: quietMoves(from: coord))
                }
            }
        }

        return captures.isEmpty ? quiets : captures
    }

    public var hasMandatoryCapture: Bool {
        legalMoves().contains(where: \.isCapture)
    }

    public func legalMoves(from coord: CheckersCoord) -> [CheckersMove] {
        legalMoves().filter { $0.from == coord }
    }

    private func moveDirections(for piece: CheckersPiece) -> [(Int, Int)] {
        if piece.isKing {
            return [(-1, -1), (-1, 1), (1, -1), (1, 1)]
        }
        let dr = piece.color.forwardRowDelta
        return [(dr, -1), (dr, 1)]
    }

    private func captureMoves(from coord: CheckersCoord) -> [CheckersMove] {
        guard let piece = piece(at: coord) else { return [] }
        var result: [CheckersMove] = []
        for (dr, dc) in moveDirections(for: piece) {
            let mid = CheckersCoord(row: coord.row + dr, col: coord.col + dc)
            let dest = CheckersCoord(row: coord.row + dr * 2, col: coord.col + dc * 2)
            guard isValid(mid), isValid(dest),
                  let middlePiece = board[mid.row][mid.col],
                  middlePiece.color == piece.color.opponent,
                  board[dest.row][dest.col] == nil else { continue }
            result.append(CheckersMove(from: coord, to: dest, captured: mid))
        }
        return result
    }

    private func quietMoves(from coord: CheckersCoord) -> [CheckersMove] {
        guard let piece = piece(at: coord) else { return [] }
        var result: [CheckersMove] = []
        for (dr, dc) in moveDirections(for: piece) {
            let dest = CheckersCoord(row: coord.row + dr, col: coord.col + dc)
            guard isValid(dest), board[dest.row][dest.col] == nil else { continue }
            result.append(CheckersMove(from: coord, to: dest, captured: nil))
        }
        return result
    }

    @discardableResult
    public mutating func apply(_ move: CheckersMove) -> Bool {
        guard legalMoves().contains(move),
              var movingPiece = board[move.from.row][move.from.col] else {
            return false
        }

        board[move.from.row][move.from.col] = nil
        var promotedNow = false
        if !movingPiece.isKing && move.to.row == movingPiece.color.promotionRow {
            movingPiece.isKing = true
            promotedNow = true
        }
        board[move.to.row][move.to.col] = movingPiece
        lastMove = move
        moveCount += 1

        if let cap = move.captured {
            board[cap.row][cap.col] = nil
            if movingPiece.color == .light {
                capturedByLight += 1
            } else {
                capturedByDark += 1
            }
            if !promotedNow && !captureMoves(from: move.to).isEmpty {
                forcedJumpFrom = move.to
                return true
            }
        }

        forcedJumpFrom = nil
        currentTurn = currentTurn.opponent
        evaluateWinner()
        return true
    }

    private mutating func evaluateWinner() {
        var lightCount = 0
        var darkCount = 0
        for row in board {
            for cell in row {
                if cell?.color == .light { lightCount += 1 }
                if cell?.color == .dark { darkCount += 1 }
            }
        }
        if lightCount == 0 {
            winner = .dark
            return
        }
        if darkCount == 0 {
            winner = .light
            return
        }
        if legalMoves().isEmpty {
            winner = currentTurn.opponent
        }
    }
}

public enum CheckersAI {
    public static func bestMove(in engine: CheckersEngine, depth: Int) -> CheckersMove? {
        let moves = engine.legalMoves()
        guard !moves.isEmpty else { return nil }
        if moves.count == 1 { return moves[0] }

        let aiColor = engine.currentTurn
        var bestScore = Int.min
        var bestCandidates: [CheckersMove] = []

        for move in moves {
            var next = engine
            next.apply(move)
            let score = minimax(
                state: next,
                depth: max(depth - (next.currentTurn == aiColor ? 0 : 1), 0),
                alpha: Int.min + 1,
                beta: Int.max - 1,
                maximizingColor: aiColor
            )
            if score > bestScore {
                bestScore = score
                bestCandidates = [move]
            } else if score == bestScore {
                bestCandidates.append(move)
            }
        }
        return bestCandidates.randomElement() ?? moves.first
    }

    private static func minimax(
        state: CheckersEngine,
        depth: Int,
        alpha: Int,
        beta: Int,
        maximizingColor: CheckersColor
    ) -> Int {
        if let winner = state.winner {
            return winner == maximizingColor ? (100_000 + depth) : (-100_000 - depth)
        }
        if depth <= 0 && state.forcedJumpFrom == nil {
            return evaluate(state, for: maximizingColor)
        }

        let moves = state.legalMoves()
        guard !moves.isEmpty else {
            return state.currentTurn == maximizingColor ? -100_000 : 100_000
        }

        var alpha = alpha
        var beta = beta
        let isMaximizing = state.currentTurn == maximizingColor

        if isMaximizing {
            var value = Int.min
            for move in moves {
                var child = state
                child.apply(move)
                let nextDepth = child.currentTurn == state.currentTurn ? depth : depth - 1
                value = max(value, minimax(state: child, depth: nextDepth, alpha: alpha, beta: beta, maximizingColor: maximizingColor))
                alpha = max(alpha, value)
                if beta <= alpha { break }
            }
            return value
        } else {
            var value = Int.max
            for move in moves {
                var child = state
                child.apply(move)
                let nextDepth = child.currentTurn == state.currentTurn ? depth : depth - 1
                value = min(value, minimax(state: child, depth: nextDepth, alpha: alpha, beta: beta, maximizingColor: maximizingColor))
                beta = min(beta, value)
                if beta <= alpha { break }
            }
            return value
        }
    }

    private static func evaluate(_ state: CheckersEngine, for color: CheckersColor) -> Int {
        var score = 0
        for row in 0..<CheckersEngine.boardSize {
            for col in 0..<CheckersEngine.boardSize {
                guard let piece = state.board[row][col] else { continue }
                var pieceValue = piece.isKing ? 185 : 100
                // Center control bonus
                if (2...5).contains(col) && (2...5).contains(row) {
                    pieceValue += 12
                }
                // Advancement bonus for men
                if !piece.isKing {
                    let progress = piece.color == .light ? (7 - row) : row
                    pieceValue += progress * 4
                    // Back-row defense bonus
                    if (piece.color == .light && row == 7) || (piece.color == .dark && row == 0) {
                        pieceValue += 10
                    }
                }
                if piece.color == color {
                    score += pieceValue
                } else {
                    score -= pieceValue
                }
            }
        }
        return score
    }
}

private struct CheckersSaveFile: Codable {
    var engine: CheckersEngine
    var mode: CheckersMode
    var matchID: UUID
}

@MainActor
public final class CheckersSession: ObservableObject {
    @Published public private(set) var engine: CheckersEngine
    @Published public private(set) var mode: CheckersMode
    @Published public var selectedCoord: CheckersCoord?
    @Published public private(set) var isAIThinking = false
    @Published public private(set) var canUndo = false

    public private(set) var matchID: UUID
    private var undoHistory: [CheckersEngine] = []
    private let saveURL: URL?
    private(set) var side: CheckersColor?
    private var send: ((PeerTurn) -> Void)?

    init(host: Bool, send: @escaping (PeerTurn) -> Void) {
        saveURL = nil
        engine = CheckersEngine()
        matchID = UUID()
        mode = .localTwoPlayer
        side = host ? .light : .dark
        self.send = send
    }

    func accept(_ turn: PeerTurn) -> Bool {
        guard let side, engine.currentTurn == side.opponent, engine.winner == nil,
              case .move(let move) = turn, engine.apply(move) else { return false }
        selectedCoord = nil
        return true
    }

    private var turnTask: Task<Void, Never>?

    public init(saveURL: URL = AxolotlStorage.fileURL(named: "checkers-save.json")) {
        self.saveURL = saveURL
        if let saved = AxolotlStorage.load(CheckersSaveFile.self, from: saveURL),
           saved.engine.board.count == CheckersEngine.boardSize,
           saved.engine.board.allSatisfy({ $0.count == CheckersEngine.boardSize }),
           saved.engine.winner != nil || !saved.engine.legalMoves().isEmpty {
            self.engine = saved.engine
            self.mode = saved.mode
            self.matchID = saved.matchID
            self.selectedCoord = saved.engine.forcedJumpFrom
            triggerAITurn()
        } else {
            self.engine = CheckersEngine()
            self.mode = .tacticalAI
            self.matchID = UUID()
        }
    }

    public var hasResumableGame: Bool {
        engine.moveCount > 0 && engine.winner == nil
    }

    public var validDestinationsForSelection: Set<CheckersCoord> {
        guard let selectedCoord else { return [] }
        return Set(engine.legalMoves(from: selectedCoord).map(\.to))
    }

    public func selectMode(_ newMode: CheckersMode) {
        guard side == nil, newMode != mode else { return }
        turnTask?.cancel()
        isAIThinking = false
        selectedCoord = engine.forcedJumpFrom
        if mode == .localTwoPlayer || newMode == .localTwoPlayer {
            undoHistory.removeAll()
            canUndo = false
        }
        mode = newMode
        persist()
        if newMode != .localTwoPlayer && engine.currentTurn == .dark && engine.winner == nil {
            triggerAITurn()
        }
    }

    public func newGame() {
        guard side == nil else { return }
        turnTask?.cancel()
        engine = CheckersEngine()
        matchID = UUID()
        selectedCoord = nil
        undoHistory.removeAll()
        canUndo = false
        isAIThinking = false
        persist()
    }

    public func undo() {
        guard !isAIThinking, let previous = undoHistory.popLast() else { return }
        engine = previous
        selectedCoord = engine.forcedJumpFrom
        canUndo = !undoHistory.isEmpty
        persist()
    }

    public func tapSquare(_ coord: CheckersCoord, onPulse: @escaping (HaloPulseKind) -> Void) {
        guard !isAIThinking, engine.winner == nil, side == nil || side == engine.currentTurn else { return }
        if mode != .localTwoPlayer && engine.currentTurn == .dark { return }

        if let selected = selectedCoord,
           let move = engine.legalMoves(from: selected).first(where: { $0.to == coord }) {
            if side == nil && engine.forcedJumpFrom == nil {
                undoHistory.append(engine)
                if undoHistory.count > 20 { undoHistory.removeFirst() }
                canUndo = true
            }

            guard engine.apply(move) else { return }
            send?(.move(move))
            NSHapticFeedbackManager.defaultPerformer.perform(move.isCapture ? .levelChange : .alignment, performanceTime: .now)
            selectedCoord = engine.forcedJumpFrom
            persist()

            if let winner = engine.winner {
                onPulse(winner == .light ? .success : .alert)
                return
            }

            if mode != .localTwoPlayer && engine.currentTurn == .dark {
                triggerAITurn(onPulse: onPulse)
            }
            return
        }

        if let forced = engine.forcedJumpFrom {
            selectedCoord = forced
            return
        }

        let movesFromTap = engine.legalMoves(from: coord)
        if !movesFromTap.isEmpty {
            selectedCoord = coord
        } else {
            selectedCoord = nil
        }
    }

    private func triggerAITurn(onPulse: ((HaloPulseKind) -> Void)? = nil) {
        guard mode != .localTwoPlayer, engine.currentTurn == .dark, engine.winner == nil else { return }
        isAIThinking = true
        let snapshot = engine
        let depth = mode.searchDepth

        turnTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            let chosen = await Task.detached(priority: .userInitiated) {
                CheckersAI.bestMove(in: snapshot, depth: depth)
            }.value
            guard !Task.isCancelled, let self else { return }
            guard let chosen, self.engine == snapshot else {
                self.isAIThinking = false
                return
            }
            self.engine.apply(chosen)
            self.persist()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)

            if let winner = self.engine.winner {
                self.isAIThinking = false
                onPulse?(winner == .light ? .success : .alert)
                return
            }

            if self.engine.currentTurn == .dark {
                // Multi-jump continuation for AI
                self.triggerAITurn(onPulse: onPulse)
            } else {
                self.isAIThinking = false
                self.selectedCoord = self.engine.forcedJumpFrom
            }
        }
    }

    private func persist() {
        guard let saveURL else { return }
        AxolotlStorage.save(CheckersSaveFile(engine: engine, mode: mode, matchID: matchID), to: saveURL)
    }
}
