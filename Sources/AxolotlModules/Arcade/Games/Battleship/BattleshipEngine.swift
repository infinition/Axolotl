import AppKit
import AxolotlKit
import Foundation

public struct GridCoord: Codable, Hashable, Sendable {
    public let row: Int
    public let col: Int

    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }
}

public enum ShipOrientation: String, Codable, Sendable {
    case horizontal
    case vertical

    public var toggled: ShipOrientation {
        self == .horizontal ? .vertical : .horizontal
    }
}

public struct NavalShip: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let length: Int
    public var origin: GridCoord
    public var orientation: ShipOrientation

    public init(id: String, length: Int, origin: GridCoord, orientation: ShipOrientation) {
        self.id = id
        self.length = length
        self.origin = origin
        self.orientation = orientation
    }

    public var cells: [GridCoord] {
        (0..<length).map { step in
            switch orientation {
            case .horizontal: GridCoord(row: origin.row, col: origin.col + step)
            case .vertical: GridCoord(row: origin.row + step, col: origin.col)
            }
        }
    }

    public func isSunk(hits: Set<GridCoord>) -> Bool {
        cells.allSatisfy { hits.contains($0) }
    }
}

public enum ShotOutcome: Codable, Equatable, Sendable {
    case miss
    case hit
    case sunk(String)
}

public struct BattleshipTurnPayload: Codable, Equatable, Sendable {
    public let coord: GridCoord
    public let outcome: ShotOutcome

    public init(coord: GridCoord, outcome: ShotOutcome) {
        self.coord = coord
        self.outcome = outcome
    }

    public func toTurnEnvelope(matchID: UUID, senderID: String, sequence: Int) throws -> TurnEnvelope {
        let data = try JSONEncoder().encode(self)
        return TurnEnvelope(gameID: "battleship", matchID: matchID, senderID: senderID, sequence: sequence, payload: data)
    }

    public static func fromTurnEnvelope(_ envelope: TurnEnvelope) throws -> BattleshipTurnPayload {
        try JSONDecoder().decode(BattleshipTurnPayload.self, from: envelope.payload)
    }
}

public enum BattleshipPhase: String, Codable, Equatable, Sendable {
    case setup
    case playing
    case playerWon
    case aiWon
}

public struct BattleshipEngine: Codable, Equatable, Sendable {
    public static let gridSize = 8
    public static let fleetSpec: [(id: String, length: Int)] = [
        ("carrier", 4),
        ("cruiser", 3),
        ("destroyer", 3),
        ("submarine", 2),
        ("patrol", 2)
    ]

    public var phase: BattleshipPhase
    public var playerShips: [NavalShip]
    public var enemyShips: [NavalShip]
    public var playerShots: Set<GridCoord>
    public var enemyShots: Set<GridCoord>
    public var aiUnsunkHits: [GridCoord]
    public var isPlayerTurn: Bool
    public var lastOutcome: ShotOutcome?
    public var lastShotCoord: GridCoord?

    public init() {
        self.phase = .setup
        self.playerShips = Self.generateRandomFleet()
        self.enemyShips = Self.generateRandomFleet()
        self.playerShots = []
        self.enemyShots = []
        self.aiUnsunkHits = []
        self.isPlayerTurn = true
        self.lastOutcome = nil
        self.lastShotCoord = nil
    }

    public static func isValidCoord(_ c: GridCoord) -> Bool {
        c.row >= 0 && c.row < gridSize && c.col >= 0 && c.col < gridSize
    }

    public static func canPlace(_ ship: NavalShip, among existing: [NavalShip]) -> Bool {
        let occupied = Set(existing.filter { $0.id != ship.id }.flatMap(\.cells))
        for cell in ship.cells {
            if !isValidCoord(cell) || occupied.contains(cell) {
                return false
            }
        }
        return true
    }

    public static func generateRandomFleet() -> [NavalShip] {
        for _ in 0..<200 {
            var placed: [NavalShip] = []
            var ok = true
            for spec in fleetSpec {
                var placedShip: NavalShip?
                for _ in 0..<80 {
                    let orientation: ShipOrientation = Bool.random() ? .horizontal : .vertical
                    let maxRow = orientation == .vertical ? gridSize - spec.length : gridSize - 1
                    let maxCol = orientation == .horizontal ? gridSize - spec.length : gridSize - 1
                    let origin = GridCoord(row: Int.random(in: 0...maxRow), col: Int.random(in: 0...maxCol))
                    let candidate = NavalShip(id: spec.id, length: spec.length, origin: origin, orientation: orientation)
                    if canPlace(candidate, among: placed) {
                        placedShip = candidate
                        break
                    }
                }
                if let ship = placedShip {
                    placed.append(ship)
                } else {
                    ok = false
                    break
                }
            }
            if ok { return placed }
        }

        // Deterministic fallback layout
        return [
            NavalShip(id: "carrier", length: 4, origin: GridCoord(row: 0, col: 0), orientation: .horizontal),
            NavalShip(id: "cruiser", length: 3, origin: GridCoord(row: 2, col: 1), orientation: .horizontal),
            NavalShip(id: "destroyer", length: 3, origin: GridCoord(row: 4, col: 2), orientation: .horizontal),
            NavalShip(id: "submarine", length: 2, origin: GridCoord(row: 6, col: 0), orientation: .horizontal),
            NavalShip(id: "patrol", length: 2, origin: GridCoord(row: 6, col: 5), orientation: .horizontal)
        ]
    }

    public mutating func randomizePlayerFleet() {
        guard phase == .setup else { return }
        playerShips = Self.generateRandomFleet()
    }

    @discardableResult
    public mutating func rotatePlayerShip(id: String) -> Bool {
        guard phase == .setup, let idx = playerShips.firstIndex(where: { $0.id == id }) else { return false }
        var candidate = playerShips[idx]
        candidate.orientation = candidate.orientation.toggled
        if Self.canPlace(candidate, among: playerShips) {
            playerShips[idx] = candidate
            return true
        }
        // Try shifting slightly inward if near board edge
        for shift in 1..<candidate.length {
            var shifted = candidate
            if candidate.orientation == .horizontal {
                shifted.origin = GridCoord(row: candidate.origin.row, col: candidate.origin.col - shift)
            } else {
                shifted.origin = GridCoord(row: candidate.origin.row - shift, col: candidate.origin.col)
            }
            if Self.canPlace(shifted, among: playerShips) {
                playerShips[idx] = shifted
                return true
            }
        }
        return false
    }

    @discardableResult
    public mutating func movePlayerShip(id: String, to origin: GridCoord) -> Bool {
        guard phase == .setup, let idx = playerShips.firstIndex(where: { $0.id == id }) else { return false }
        var candidate = playerShips[idx]
        candidate.origin = origin
        if Self.canPlace(candidate, among: playerShips) {
            playerShips[idx] = candidate
            return true
        }
        return false
    }

    public mutating func startBattle() {
        guard phase == .setup else { return }
        phase = .playing
        isPlayerTurn = true
    }

    public var playerHitsOnEnemy: Set<GridCoord> {
        let enemyCells = Set(enemyShips.flatMap(\.cells))
        return playerShots.intersection(enemyCells)
    }

    public var enemyHitsOnPlayer: Set<GridCoord> {
        let playerCells = Set(playerShips.flatMap(\.cells))
        return enemyShots.intersection(playerCells)
    }

    public var enemyShipsRemaining: Int {
        let hits = playerHitsOnEnemy
        return enemyShips.filter { !$0.isSunk(hits: hits) }.count
    }

    public var playerShipsRemaining: Int {
        let hits = enemyHitsOnPlayer
        return playerShips.filter { !$0.isSunk(hits: hits) }.count
    }

    public var playerAccuracyPercent: Int {
        guard !playerShots.isEmpty else { return 0 }
        return Int((Double(playerHitsOnEnemy.count) / Double(playerShots.count) * 100.0).rounded())
    }

    public func enemyShip(at coord: GridCoord) -> NavalShip? {
        enemyShips.first { $0.cells.contains(coord) }
    }

    public func playerShip(at coord: GridCoord) -> NavalShip? {
        playerShips.first { $0.cells.contains(coord) }
    }

    @discardableResult
    public mutating func firePlayerShot(at coord: GridCoord) -> ShotOutcome? {
        guard phase == .playing, isPlayerTurn, Self.isValidCoord(coord), !playerShots.contains(coord) else {
            return nil
        }
        playerShots.insert(coord)
        lastShotCoord = coord

        let outcome: ShotOutcome
        if let ship = enemyShip(at: coord) {
            if ship.isSunk(hits: playerHitsOnEnemy) {
                outcome = .sunk(ship.id)
            } else {
                outcome = .hit
            }
        } else {
            outcome = .miss
        }
        lastOutcome = outcome

        if enemyShipsRemaining == 0 {
            phase = .playerWon
        } else {
            isPlayerTurn = false
        }
        return outcome
    }

    @discardableResult
    public mutating func fireAIShot() -> (GridCoord, ShotOutcome)? {
        guard phase == .playing, !isPlayerTurn else { return nil }
        guard let coord = BattleshipAI.chooseShot(in: self) else { return nil }
        enemyShots.insert(coord)

        let outcome: ShotOutcome
        if let ship = playerShip(at: coord) {
            aiUnsunkHits.append(coord)
            if ship.isSunk(hits: enemyHitsOnPlayer) {
                let sunkCells = Set(ship.cells)
                aiUnsunkHits.removeAll { sunkCells.contains($0) }
                outcome = .sunk(ship.id)
            } else {
                outcome = .hit
            }
        } else {
            outcome = .miss
        }

        if playerShipsRemaining == 0 {
            phase = .aiWon
        } else {
            isPlayerTurn = true
        }
        return (coord, outcome)
    }
}

public enum BattleshipAI {
    public static func chooseShot(in engine: BattleshipEngine) -> GridCoord? {
        let fired = engine.enemyShots
        let available: (GridCoord) -> Bool = {
            BattleshipEngine.isValidCoord($0) && !fired.contains($0)
        }

        // Target mode: follow axis if 2+ unsunk hits align
        if engine.aiUnsunkHits.count >= 2 {
            let sortedByRow = engine.aiUnsunkHits.sorted { ($0.row, $0.col) < ($1.row, $1.col) }
            let sameRow = sortedByRow.allSatisfy { $0.row == sortedByRow[0].row }
            let sameCol = sortedByRow.allSatisfy { $0.col == sortedByRow[0].col }

            if sameRow, let first = sortedByRow.first, let last = sortedByRow.last {
                let ends = [
                    GridCoord(row: first.row, col: first.col - 1),
                    GridCoord(row: last.row, col: last.col + 1)
                ].filter(available)
                if let pick = ends.randomElement() {
                    return pick
                }
            }
            if sameCol, let first = sortedByRow.first, let last = sortedByRow.last {
                let ends = [
                    GridCoord(row: first.row - 1, col: first.col),
                    GridCoord(row: last.row + 1, col: last.col)
                ].filter(available)
                if let pick = ends.randomElement() {
                    return pick
                }
            }
        }

        // Target mode: probe orthogonal neighbors of any unsunk hit
        if !engine.aiUnsunkHits.isEmpty {
            var neighbors: [GridCoord] = []
            for hit in engine.aiUnsunkHits {
                let candidates = [
                    GridCoord(row: hit.row - 1, col: hit.col),
                    GridCoord(row: hit.row + 1, col: hit.col),
                    GridCoord(row: hit.row, col: hit.col - 1),
                    GridCoord(row: hit.row, col: hit.col + 1)
                ]
                neighbors.append(contentsOf: candidates.filter(available))
            }
            if let pick = neighbors.randomElement() {
                return pick
            }
        }

        // Hunt mode: checkerboard parity cuts search space in half
        var parityCells: [GridCoord] = []
        var fallbackCells: [GridCoord] = []
        for row in 0..<BattleshipEngine.gridSize {
            for col in 0..<BattleshipEngine.gridSize {
                let coord = GridCoord(row: row, col: col)
                guard available(coord) else { continue }
                if (row + col) % 2 == 0 {
                    parityCells.append(coord)
                } else {
                    fallbackCells.append(coord)
                }
            }
        }
        return parityCells.randomElement() ?? fallbackCells.randomElement()
    }
}

private struct BattleshipSaveFile: Codable {
    var engine: BattleshipEngine
    var matchID: UUID
}

@MainActor
public final class BattleshipSession: ObservableObject {
    @Published public private(set) var engine: BattleshipEngine
    @Published public var selectedShipID: String?
    @Published public private(set) var isAIFiring = false

    public private(set) var matchID: UUID
    private let saveURL = AxolotlStorage.fileURL(named: "battleship-save.json")

    public init() {
        if let saved = AxolotlStorage.load(BattleshipSaveFile.self, from: saveURL) {
            self.engine = saved.engine
            self.matchID = saved.matchID
        } else {
            self.engine = BattleshipEngine()
            self.matchID = UUID()
        }
    }

    public var hasResumableGame: Bool {
        engine.phase == .playing
    }

    public func newGame() {
        engine = BattleshipEngine()
        matchID = UUID()
        selectedShipID = nil
        isAIFiring = false
        persist()
    }

    public func randomizeFleet() {
        engine.randomizePlayerFleet()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        persist()
    }

    public func rotateSelectedShip() {
        let targetID = selectedShipID ?? engine.playerShips.first?.id
        guard let targetID else { return }
        selectedShipID = targetID
        if engine.rotatePlayerShip(id: targetID) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            persist()
        }
    }

    public func tapPlayerCell(_ coord: GridCoord) {
        guard engine.phase == .setup else { return }
        if let ship = engine.playerShip(at: coord) {
            if selectedShipID == ship.id {
                _ = engine.rotatePlayerShip(id: ship.id)
            } else {
                selectedShipID = ship.id
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            persist()
            return
        }
        if let selectedShipID, engine.movePlayerShip(id: selectedShipID, to: coord) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            persist()
        }
    }

    public func startBattle() {
        selectedShipID = nil
        engine.startBattle()
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        persist()
    }

    public func fireAtEnemy(_ coord: GridCoord, onPulse: @escaping (HaloPulseKind) -> Void) {
        guard engine.phase == .playing, engine.isPlayerTurn, !isAIFiring else { return }
        guard let outcome = engine.firePlayerShot(at: coord) else { return }
        persist()

        switch outcome {
        case .sunk:
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            onPulse(.success)
        case .hit:
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onPulse(.hover)
        case .miss:
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }

        if engine.phase == .playerWon {
            onPulse(.success)
            return
        }

        isAIFiring = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 340_000_000)
            guard let self, self.engine.phase == .playing, !self.engine.isPlayerTurn else {
                self?.isAIFiring = false
                return
            }
            if let (_, aiOutcome) = self.engine.fireAIShot() {
                self.persist()
                if case .sunk = aiOutcome {
                    onPulse(.alert)
                }
                if self.engine.phase == .aiWon {
                    onPulse(.alert)
                }
            }
            self.isAIFiring = false
        }
    }

    private func persist() {
        AxolotlStorage.save(BattleshipSaveFile(engine: engine, matchID: matchID), to: saveURL)
    }
}
