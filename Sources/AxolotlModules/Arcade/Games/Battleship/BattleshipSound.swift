import AppKit
import Foundation

public enum BattleshipSoundEffect: CaseIterable, Hashable, Sendable {
    case miss
    case hit
    case sunk
    case enemyMiss
    case enemyHit
    case enemySunk
    case victory
    case defeat
}

@MainActor
public final class BattleshipSoundPlayer {
    public static let shared = BattleshipSoundPlayer()

    public var volume: Float = 0.35

    private var cache: [BattleshipSoundEffect: Data] = [:]
    private var active: [(token: UUID, sound: NSSound)] = []

    private init() {}

    public func play(_ effect: BattleshipSoundEffect) {
        let data: Data
        if let cached = cache[effect] {
            data = cached
        } else {
            let generated = Self.generatedData(for: effect)
            cache[effect] = generated
            data = generated
        }
        guard let sound = NSSound(data: data) else { return }
        sound.volume = volume
        let token = UUID()
        active.append((token, sound))
        sound.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.active.removeAll { $0.token == token }
        }
    }

    static func generatedData(for effect: BattleshipSoundEffect) -> Data {
        wavData(from: renderSamples(for: effect))
    }

    private static func renderSamples(for effect: BattleshipSoundEffect) -> [Double] {
        let sampleRate = 44_100.0
        let duration: Double = switch effect {
        case .miss: 0.28
        case .enemyMiss: 0.22
        case .hit: 0.38
        case .enemyHit: 0.36
        case .sunk: 0.75
        case .enemySunk: 0.85
        case .victory: 0.95
        case .defeat: 1.0
        }
        let count = Int(duration * sampleRate)
        var samples = [Double](repeating: 0, count: count)
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        var smoothedNoise = 0.0

        func noise() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let raw = Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x3FFF_FFFF)
            return raw - 1.0
        }

        for index in 0..<count {
            let t = Double(index) / sampleRate
            let sample: Double
            switch effect {
            case .miss, .enemyMiss:
                let rate = effect == .miss ? 0.18 : 0.10
                smoothedNoise += (noise() - smoothedNoise) * rate
                let decay = effect == .miss ? 11.0 : 16.0
                let env = min(t / 0.005, 1) * exp(-t * decay)
                sample = smoothedNoise * env * 0.95
            case .hit:
                let thump = sin(2 * .pi * 150 * t) * exp(-t * 14)
                let ping = sin(2 * .pi * 1180 * t) * exp(-t * 16) * 0.45
                let crunch = noise() * exp(-t * 22) * 0.5
                let env = min(t / 0.004, 1)
                sample = (thump * 0.85 + ping + crunch) * env * 0.85
            case .sunk, .enemySunk:
                let env = min(t / 0.006, 1)
                let frequency = max(420 - t * 520, 55)
                let sweep = sin(2 * .pi * frequency * t) * exp(-t * 4.5)
                let rumble = noise() * exp(-t * 5) * 0.55
                let boom = sin(2 * .pi * 70 * t) * exp(-t * 6) * 0.9
                var mixed = sweep * 0.5 + rumble + boom
                if effect == .enemySunk {
                    let square = sin(2 * .pi * 660 * t) >= 0 ? 1.0 : -1.0
                    mixed += square * 0.25 * min(t / 0.02, 1) * exp(-t * 5)
                }
                sample = mixed * env * 0.85
            case .enemyHit:
                let frequency: Double = t < 0.11 ? 620 : 465
                let beep = sin(2 * .pi * frequency * t) * exp(-t * 7)
                let thump = sin(2 * .pi * 110 * t) * exp(-t * 12) * 0.6
                let env = min(t / 0.004, 1)
                sample = (beep * 0.7 + thump) * env * 0.85
            case .victory:
                let notes: [(frequency: Double, start: Double)] = [
                    (523.25, 0.0),
                    (659.25, 0.12),
                    (783.99, 0.24),
                    (1046.5, 0.36)
                ]
                var sum = 0.0
                for note in notes where t >= note.start {
                    let local = t - note.start
                    let env = min(local / 0.005, 1) * exp(-local * 6)
                    sum += (sin(2 * .pi * note.frequency * local) + 0.3 * sin(4 * .pi * note.frequency * local)) * env
                }
                sample = sum * 0.45
            case .defeat:
                let notes: [(frequency: Double, start: Double)] = [
                    (392.0, 0.0),
                    (329.63, 0.14),
                    (261.63, 0.28),
                    (196.0, 0.42)
                ]
                var sum = 0.0
                for note in notes where t >= note.start {
                    let local = t - note.start
                    let env = min(local / 0.006, 1) * exp(-local * 5)
                    sum += (sin(2 * .pi * note.frequency * local) + 0.25 * sin(4 * .pi * note.frequency * local)) * env
                }
                sample = sum * 0.5
            }
            samples[index] = max(-0.95, min(0.95, sample))
        }
        return samples
    }

    private static func wavData(from samples: [Double], sampleRate: UInt32 = 44_100) -> Data {
        let dataSize = UInt32(samples.count * 2)
        let chunkSize = 36 + dataSize
        var data = Data()
        data.reserveCapacity(Int(44 + dataSize))

        func appendLE32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func appendLE16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: Array("RIFF".utf8))
        appendLE32(chunkSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendLE32(16)
        appendLE16(1)
        appendLE16(1)
        appendLE32(sampleRate)
        appendLE32(sampleRate * 2)
        appendLE16(2)
        appendLE16(16)
        data.append(contentsOf: Array("data".utf8))
        appendLE32(dataSize)
        for sample in samples {
            var value = Int16(max(-1, min(1, sample)) * 32_000)
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        return data
    }
}
