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

    public var notation: String {
        let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
        guard letters.indices.contains(col), row >= 0, row < BattleshipEngine.gridSize else {
            return "\(row),\(col)"
        }
        return "\(letters[col])\(row + 1)"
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
    var confirmedHits: Set<GridCoord>?
    public var playerShots: Set<GridCoord>
    public var enemyShots: Set<GridCoord>
    public var aiUnsunkHits: [GridCoord]
    public var isPlayerTurn: Bool
    public var lastOutcome: ShotOutcome?
    public var lastShotCoord: GridCoord?
    public var lastEnemyShotCoord: GridCoord?
    public var lastEnemyOutcome: ShotOutcome?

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
        self.lastEnemyShotCoord = nil
        self.lastEnemyOutcome = nil
    }

    public static func isValidCoord(_ c: GridCoord) -> Bool {
        c.row >= 0 && c.row < gridSize && c.col >= 0 && c.col < gridSize
    }

    public static func canPlace(_ ship: NavalShip, among existing: [NavalShip]) -> Bool {
        guard isValidCoord(ship.origin), (1...gridSize).contains(ship.length) else { return false }
        let occupied = Set(existing.filter { $0.id != ship.id }.flatMap(\.cells))
        for cell in ship.cells {
            if !isValidCoord(cell) || occupied.contains(cell) {
                return false
            }
        }
        return true
    }

    var isPlayableSave: Bool {
        for ships in [playerShips, enemyShips] {
            guard ships.count == Self.fleetSpec.count,
                  Self.fleetSpec.allSatisfy({ spec in
                      ships.contains { $0.id == spec.id && $0.length == spec.length && Self.isValidCoord($0.origin) }
                  }), ships.allSatisfy({ Self.canPlace($0, among: ships) }) else { return false }
        }
        guard playerShots.allSatisfy(Self.isValidCoord), enemyShots.allSatisfy(Self.isValidCoord) else { return false }
        return phase != .playing || (enemyShipsRemaining > 0 && playerShipsRemaining > 0)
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
        lastOutcome = nil
        lastShotCoord = nil
        lastEnemyShotCoord = nil
        lastEnemyOutcome = nil
    }

    public var playerHitsOnEnemy: Set<GridCoord> {
        if let confirmedHits { return confirmedHits }
        let enemyCells = Set(enemyShips.flatMap(\.cells))
        return playerShots.intersection(enemyCells)
    }

    public var enemyHitsOnPlayer: Set<GridCoord> {
        let playerCells = Set(playerShips.flatMap(\.cells))
        return enemyShots.intersection(playerCells)
    }

    public var enemyShipsRemaining: Int {
        if confirmedHits != nil { return Self.fleetSpec.count - enemyShips.count }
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
        lastEnemyShotCoord = coord
        lastEnemyOutcome = outcome

        if playerShipsRemaining == 0 {
            phase = .aiWon
        } else {
            isPlayerTurn = true
        }
        return (coord, outcome)
    }
}

public enum BattleshipAI {
    public struct Knowledge: Equatable, Sendable {
        public let firedShots: Set<GridCoord>
        public let unsunkHits: [GridCoord]

        public init(firedShots: Set<GridCoord>, unsunkHits: [GridCoord]) {
            self.firedShots = firedShots
            self.unsunkHits = unsunkHits
        }

        public init(engine: BattleshipEngine) {
            self.firedShots = engine.enemyShots
            self.unsunkHits = engine.aiUnsunkHits
        }
    }

    public static func chooseShot(in engine: BattleshipEngine) -> GridCoord? {
        chooseShot(knowledge: Knowledge(engine: engine))
    }

    public static func chooseShot<K: RandomNumberGenerator>(
        in engine: BattleshipEngine,
        using generator: inout K
    ) -> GridCoord? {
        chooseShot(knowledge: Knowledge(engine: engine), using: &generator)
    }

    public static func chooseShot(knowledge: Knowledge) -> GridCoord? {
        var generator = SystemRandomNumberGenerator()
        return chooseShot(knowledge: knowledge, using: &generator)
    }

    public static func chooseShot<K: RandomNumberGenerator>(
        knowledge: Knowledge,
        using generator: inout K
    ) -> GridCoord? {
        guard let tier = prioritizedCandidates(for: knowledge).first(where: { !$0.isEmpty }) else {
            return nil
        }
        return tier.randomElement(using: &generator)
    }

    public static func prioritizedCandidates(for knowledge: Knowledge) -> [[GridCoord]] {
        let fired = knowledge.firedShots
        let available: (GridCoord) -> Bool = {
            BattleshipEngine.isValidCoord($0) && !fired.contains($0)
        }
        let hits = knowledge.unsunkHits.filter(BattleshipEngine.isValidCoord)

        var lineEnds: [GridCoord] = []
        var neighbors: [GridCoord] = []
        var parity: [GridCoord] = []
        var fallback: [GridCoord] = []

        if hits.count >= 2 {
            let sorted = hits.sorted { ($0.row, $0.col) < ($1.row, $1.col) }
            let sameRow = sorted.allSatisfy { $0.row == sorted[0].row }
            let sameCol = sorted.allSatisfy { $0.col == sorted[0].col }
            if sameRow, let first = sorted.first, let last = sorted.last {
                lineEnds.append(contentsOf: [
                    GridCoord(row: first.row, col: first.col - 1),
                    GridCoord(row: last.row, col: last.col + 1)
                ].filter(available))
            } else if sameCol, let first = sorted.first, let last = sorted.last {
                lineEnds.append(contentsOf: [
                    GridCoord(row: first.row - 1, col: first.col),
                    GridCoord(row: last.row + 1, col: last.col)
                ].filter(available))
            }
        }

        var seenNeighbors = Set<GridCoord>()
        for hit in hits {
            let orthogonal = [
                GridCoord(row: hit.row - 1, col: hit.col),
                GridCoord(row: hit.row + 1, col: hit.col),
                GridCoord(row: hit.row, col: hit.col - 1),
                GridCoord(row: hit.row, col: hit.col + 1)
            ]
            for candidate in orthogonal where available(candidate) && seenNeighbors.insert(candidate).inserted {
                neighbors.append(candidate)
            }
        }

        for row in 0..<BattleshipEngine.gridSize {
            for col in 0..<BattleshipEngine.gridSize {
                let coord = GridCoord(row: row, col: col)
                guard available(coord) else { continue }
                if (row + col) % 2 == 0 {
                    parity.append(coord)
                } else {
                    fallback.append(coord)
                }
            }
        }
        return [lineEnds, neighbors, parity, fallback]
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
    private let saveURL: URL?
    private var send: ((PeerTurn) -> Void)?
    private var host = false
    private var pendingShot: GridCoord?
    @Published private(set) var peerReady = false
    var online: Bool { send != nil }

    init(host: Bool, send: @escaping (PeerTurn) -> Void) {
        saveURL = nil
        matchID = UUID()
        var board = BattleshipEngine()
        board.enemyShips = []
        board.confirmedHits = []
        engine = board
        self.host = host
        self.send = send
    }

    func accept(_ turn: PeerTurn) -> Bool {
        guard online else { return false }
        if case .ready = turn {
            guard !peerReady else { return false }
            peerReady = true
            if engine.phase == .playing { engine.isPlayerTurn = host }
            return true
        }
        guard engine.phase == .playing, peerReady, !engine.isPlayerTurn else { return false }
        switch turn {
        case .shot(let coord):
            guard pendingShot == nil, BattleshipEngine.isValidCoord(coord), !engine.enemyShots.contains(coord) else { return false }
            engine.enemyShots.insert(coord)
            let ship = engine.playerShip(at: coord)
            let sunk = ship.flatMap { $0.isSunk(hits: engine.enemyHitsOnPlayer) ? $0 : nil }
            let outcome: ShotOutcome = sunk.map { .sunk($0.id) } ?? (ship == nil ? .miss : .hit)
            engine.lastEnemyOutcome = outcome
            engine.lastEnemyShotCoord = coord
            if engine.playerShipsRemaining == 0 { engine.phase = .aiWon }
            else { engine.isPlayerTurn = true }
            send?(.reply(BattleshipTurnPayload(coord: coord, outcome: outcome), sunk))
            return true
        case .reply(let result, let revealed):
            guard let coord = pendingShot, coord == result.coord else { return false }
            var hits = engine.playerHitsOnEnemy
            if result.outcome != .miss { hits.insert(coord) }
            switch result.outcome {
            case .sunk(let id):
                guard let ship = revealed, ship.id == id,
                      BattleshipEngine.fleetSpec.contains(where: { $0.id == id && $0.length == ship.length }),
                      !engine.enemyShips.contains(where: { $0.id == id }),
                      BattleshipEngine.canPlace(ship, among: engine.enemyShips),
                      ship.cells.contains(coord), ship.isSunk(hits: hits) else { return false }
                engine.enemyShips.append(ship)
            default:
                guard revealed == nil else { return false }
            }
            engine.confirmedHits = hits
            engine.playerShots.insert(coord)
            engine.lastShotCoord = coord
            engine.lastOutcome = result.outcome
            pendingShot = nil
            if engine.enemyShipsRemaining == 0 { engine.phase = .playerWon }
            return true
        default: return false
        }
    }


    public init(saveURL: URL = AxolotlStorage.fileURL(named: "battleship-save.json")) {
        self.saveURL = saveURL
        if let saved = AxolotlStorage.load(BattleshipSaveFile.self, from: saveURL), saved.engine.isPlayableSave {
            self.engine = saved.engine
            self.matchID = saved.matchID
            if engine.phase == .playing && !engine.isPlayerTurn {
                scheduleReply(soundEnabled: false, onPulse: { _ in })
            }
        } else {
            self.engine = BattleshipEngine()
            self.matchID = UUID()
        }
    }

    public var hasResumableGame: Bool {
        engine.phase == .playing
    }

    public func newGame() {
        guard !online else { return }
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
        guard engine.phase == .setup else { return }
        selectedShipID = nil
        engine.startBattle()
        if online {
            engine.isPlayerTurn = host && peerReady
            send?(.ready)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        persist()
    }

    public func fireAtEnemy(
        _ coord: GridCoord,
        soundEnabled: Bool = true,
        onPulse: @escaping (HaloPulseKind) -> Void
    ) {
        guard engine.phase == .playing, engine.isPlayerTurn, !isAIFiring else { return }
        if online {
            guard peerReady, pendingShot == nil, BattleshipEngine.isValidCoord(coord),
                  !engine.playerShots.contains(coord) else { return }
            pendingShot = coord
            engine.isPlayerTurn = false
            send?(.shot(coord))
            return
        }
        guard let outcome = engine.firePlayerShot(at: coord) else { return }
        persist()

        switch outcome {
        case .sunk:
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            onPulse(.success)
            if soundEnabled {
                BattleshipSoundPlayer.shared.play(.sunk)
            }
        case .hit:
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onPulse(.hover)
            if soundEnabled {
                BattleshipSoundPlayer.shared.play(.hit)
            }
        case .miss:
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            if soundEnabled {
                BattleshipSoundPlayer.shared.play(.miss)
            }
        }

        if engine.phase == .playerWon {
            onPulse(.success)
            if soundEnabled {
                Task { @MainActor [weak self, matchID] in
                    try? await Task.sleep(nanoseconds: 360_000_000)
                    guard self?.matchID == matchID else { return }
                    BattleshipSoundPlayer.shared.play(.victory)
                }
            }
            return
        }

        scheduleReply(soundEnabled: soundEnabled, onPulse: onPulse)
    }

    private func scheduleReply(soundEnabled: Bool, onPulse: @escaping (HaloPulseKind) -> Void) {
        let match = matchID
        isAIFiring = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 340_000_000)
            guard let self, self.matchID == match else { return }
            guard self.engine.phase == .playing, !self.engine.isPlayerTurn else {
                self.isAIFiring = false
                return
            }
            if let (_, aiOutcome) = self.engine.fireAIShot() {
                self.persist()
                if case .sunk = aiOutcome {
                    onPulse(.alert)
                }
                if soundEnabled {
                    switch aiOutcome {
                    case .miss:
                        BattleshipSoundPlayer.shared.play(.enemyMiss)
                    case .hit:
                        BattleshipSoundPlayer.shared.play(.enemyHit)
                    case .sunk:
                        BattleshipSoundPlayer.shared.play(.enemySunk)
                    }
                }
                if self.engine.phase == .aiWon {
                    onPulse(.alert)
                    if soundEnabled {
                        Task { @MainActor [weak self] in
                            try? await Task.sleep(nanoseconds: 360_000_000)
                            guard self?.matchID == match else { return }
                            BattleshipSoundPlayer.shared.play(.defeat)
                        }
                    }
                }
            }
            self.isAIFiring = false
        }
    }

    private func persist() {
        guard let saveURL else { return }
        AxolotlStorage.save(BattleshipSaveFile(engine: engine, matchID: matchID), to: saveURL)
    }
}
