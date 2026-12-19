import Foundation

public struct NowPlaying: Decodable, Equatable, Sendable {
    public let title: String
    public let artist, album, parentApplicationBundleIdentifier: String?
    public let bundleIdentifier: String
    public let playing: Bool
    public let duration, elapsedTime, playbackRate: Double?
    public let timestamp: Date?
    public let artworkData: Data?
    public var owner: String { parentApplicationBundleIdentifier ?? bundleIdentifier }

    public func position(at date: Date) -> Double {
        let age = max(0, date.timeIntervalSince(timestamp ?? date))
        return min(duration ?? .infinity, max(0, (elapsedTime ?? 0) + (playing ? age * (playbackRate ?? 1) : 0)))
    }

    private struct Event: Decodable {
        let type: String
        let payload: NowPlaying?
    }

    public static func parse(_ line: Data) -> NowPlaying? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let event = try? decoder.decode(Event.self, from: line), event.type == "data",
              let track = event.payload, !track.title.isEmpty else { return nil }
        return track
    }
}
