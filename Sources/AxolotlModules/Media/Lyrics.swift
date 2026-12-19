import Foundation

public struct Lyrics: Equatable, Sendable {
    public struct Cue: Equatable, Sendable {
        public let time: Double
        public let text: String
    }
    public let cues: [Cue]
    public let plain: String

    public init(_ content: String = "") {
        var offset = 0.0
        var results = [Cue]()
        for line in content.split(whereSeparator: \.isNewline) {
            var rest = line[...]
            var stamps = [Double]()
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end]
                rest = rest[rest.index(after: end)...]
                let parts = tag.split(separator: ":")
                guard parts.count == 2, let seconds = Double(parts[1]), seconds.isFinite else { continue }
                if parts[0].lowercased() == "offset" { offset = seconds / 1000; continue }
                guard let minutes = Int(parts[0]), minutes >= 0, (0..<60).contains(seconds) else { continue }
                stamps.append(Double(minutes) * 60 + seconds)
            }
            for stamp in stamps {
                results.append(Cue(time: stamp, text: rest.trimmingCharacters(in: .whitespaces)))
            }
        }
        cues = results.sorted { $0.time < $1.time }.map { Cue(time: $0.time - offset, text: $0.text) }
        plain = cues.isEmpty ? content : cues.map(\.text).joined(separator: "\n")
    }

    public func index(at time: Double) -> Int? {
        var low = 0, high = cues.count
        while low < high {
            let mid = low + (high - low) / 2
            if cues[mid].time <= time { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }

    public static func lookup(title: String, artist: String, duration: Double) async throws -> Lyrics {
        var url = URLComponents(string: "https://lrclib.net/api/search")
        url?.queryItems = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
        guard let address = url?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: address, timeoutInterval: 12)
        request.setValue("Axolotl (https://github.com/infinition/axolotl)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try preferredResult(data, duration: duration)
    }

    public static func preferredResult(_ data: Data, duration: Double) throws -> Lyrics {
        struct Record: Decodable {
            let duration: Double?
            let syncedLyrics: String?
            let plainLyrics: String?
        }
        let matches = try JSONDecoder().decode([Record].self, from: data)
            .filter { duration <= 0 || abs(($0.duration ?? duration) - duration) <= 3 }
            .sorted { abs(($0.duration ?? .infinity) - duration) < abs(($1.duration ?? .infinity) - duration) }
        for match in matches {
            if let text = match.syncedLyrics {
                let lyrics = Lyrics(text)
                if !lyrics.cues.isEmpty, !lyrics.plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return lyrics }
            }
        }
        for match in matches {
            if let text = match.plainLyrics, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Lyrics(text) }
        }
        return Lyrics()
    }
}
