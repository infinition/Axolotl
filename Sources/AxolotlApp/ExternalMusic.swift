import AppKit
import AxolotlModules

enum MusicSource: String, CaseIterable {
    case local, music, spotify, system

    var notification: Notification.Name {
        Notification.Name(self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
    }

    var bundleID: String {
        switch self {
        case .music: "com.apple.Music"
        case .spotify: "com.spotify.client"
        case .system, .local: ""
        }
    }
}

struct RemoteTrack: Decodable {
    let title: String
    let artist: String
    let album: String
    let position: Double
    let duration: Double
    let playing: Bool
    let artwork: String?
    let lyrics: String?
}

enum PlaybackAction {
    case read, toggle, next, previous, seek(Double)
}

actor ExternalMusic {
    func read(_ source: MusicSource, action: PlaybackAction) async throws -> RemoteTrack {
        guard source == .music || source == .spotify else { throw URLError(.unsupportedURL) }
        try Task.checkCancellation()
        let command = switch action {
        case .read: ""
        case .toggle: "app.playpause()"
        case .next: "app.nextTrack()"
        case .previous: "app.previousTrack()"
        case .seek(let value): "app.playerPosition = \(value)"
        }
        let script = """
        const app = Application('\(source.bundleID)')
        if (!app.running()) throw Error()
        \(command)
        \(command.isEmpty ? "" : "delay(0.18)")
        const track = app.currentTrack
        function read(fn, fallback) { try { return fn() || fallback } catch (_) { return fallback } }
        JSON.stringify({
            title: track.name(), artist: read(() => track.artist(), ''), album: read(() => track.album(), ''),
            position: read(() => app.playerPosition(), 0), playing: app.playerState() === 'playing',
            duration: read(() => track.duration(), 0) / \(source == .spotify ? 1000 : 1),
            artwork: \(source == .spotify ? "read(() => track.artworkUrl(), '')" : "null"),
            lyrics: \(source == .music ? "read(() => track.lyrics(), '')" : "null")
        })
        """
        let data = try execute(["-l", "JavaScript", "-e", script])
        return try JSONDecoder().decode(RemoteTrack.self, from: data)
    }

    func cover(_ source: MusicSource, track: RemoteTrack) async throws -> Data? {
        if source == .spotify, let path = track.artwork, let url = URL(string: path),
           url.scheme == "https", url.host == "i.scdn.co" || url.host == "image-cdn-ak.spotifycdn.com" {
            return try await URLSession.shared.data(from: url).0
        }
        guard source == .music else { return nil }
        let output = try execute(["-e", """
        if application id "com.apple.Music" is running then
            tell application id "com.apple.Music" to get raw data of artwork 1 of current track
        end if
        """])
        let raw = String(decoding: output, as: UTF8.self)
        guard let tag = raw.range(of: "«data "), let end = raw.lastIndex(of: "»"), tag.upperBound < end else { return nil }
        var bytes = Data()
        var high: UInt8?
        for digit in raw[tag.upperBound..<end].dropFirst(4).utf8 {
            let value: UInt8
            switch digit {
            case 48...57: value = digit - 48
            case 65...70: value = digit - 55
            case 97...102: value = digit - 87
            default: return nil
            }
            if let first = high { bytes.append(first * 16 + value); high = nil } else { high = value }
        }
        return bytes
    }

    private func execute(_ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return data
    }
}
