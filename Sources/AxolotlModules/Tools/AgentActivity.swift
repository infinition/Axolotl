import AppKit
import Combine
import Foundation

public struct LimitWindow: Decodable, Equatable, Sendable {
    public let usedPercent: Double
    public let windowMinutes: Int?
    public let resetsAt: Double?
    public var remaining: Double { min(100, max(0, 100 - usedPercent)) }
}

public struct UsageReport: Equatable, Sendable {
    public let windows: [LimitWindow]
    public let timestamp: Date

    private struct Entry: Decodable {
        let type: String
        let timestamp: String
        let payload: Payload
        struct Payload: Decodable {
            let type: String
            let rateLimits: Limits
        }
        struct Limits: Decodable {
            let limitId: String?
            let primary: LimitWindow?
            let secondary: LimitWindow?
        }
    }

    public static func parse(_ data: Data) -> UsageReport? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        for line in data.split(separator: 10).reversed() where line.count < 65536 {
            guard let entry = try? decoder.decode(Entry.self, from: line),
                  entry.type == "event_msg", entry.payload.type == "token_count",
                  let date = formatter.date(from: entry.timestamp) ?? ISO8601DateFormatter().date(from: entry.timestamp)
            else { continue }
            let limits = entry.payload.rateLimits
            guard limits.limitId == nil || limits.limitId == "codex" else { continue }
            let windows = [limits.primary, limits.secondary].compactMap { $0 }
            if !windows.isEmpty { return UsageReport(windows: windows, timestamp: date) }
        }
        return nil
    }

    // Only on explicit refresh. Bound the number of files and bytes read from recent rollouts.
    static func latest() -> UsageReport? {
        let files = FileManager.default
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? files.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy/MM/dd"
        var candidates = [(URL, Date)]()
        for delta in 0..<8 {
            guard let date = Calendar.current.date(byAdding: .day, value: -delta, to: Date()) else { continue }
            let dir = home.appendingPathComponent("sessions").appendingPathComponent(format.string(from: date))
            let paths = try? files.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey])
            for path in paths ?? [] where path.pathExtension == "jsonl" && path.lastPathComponent.hasPrefix("rollout-") {
                guard let info = try? path.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey]),
                      info.isRegularFile == true, info.isSymbolicLink != true, let date = info.contentModificationDate else { continue }
                candidates.append((path, date))
            }
        }
        var best: UsageReport?
        for (path, modified) in candidates.sorted(by: { $0.1 > $1.1 }).prefix(10) {
            if let best, best.timestamp > modified { break }
            guard let file = try? FileHandle(forReadingFrom: path) else { continue }
            defer { try? file.close() }
            guard let length = try? file.seekToEnd() else { continue }
            do {
                try file.seek(toOffset: length > 524288 ? length - 524288 : 0)
                guard let data = try file.read(upToCount: 524288), let result = parse(data),
                      result.timestamp > best?.timestamp ?? .distantPast else { continue }
                best = result
            } catch { continue }
        }
        return best
    }
}

public struct AgentSession: Identifiable, Equatable {
    public enum State: String {
        case working, waiting, done, stopped
    }
    public let id: UUID
    public let client: String
    public let state: State
    public let date: Date
    var cost: Double?
    var tokens: Int?
    var fiveHour, sevenDay: Double?
    var host: String?

    @MainActor func review() -> Bool {
        let trusted = ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "com.microsoft.VSCode",
                       "com.openai.codex", "com.anthropic.claudefordesktop", "com.todesktop.230313mzl4w4u92", "com.infinition.Axolotl"]
        let preferred = host.flatMap { trusted.contains($0) ? $0 : nil }
        let target = preferred ?? (client == "cursor" ? trusted[6] : client == "codex" ? trusted[4] : trusted[5])
        return NSRunningApplication.runningApplications(withBundleIdentifier: target).first?.activate() ?? false
    }

    public init?(client: String, id: String, event: String, date: Date = Date()) {
        guard ["codex", "claude", "gemini", "cursor"].contains(client), let uuid = UUID(uuidString: id) else { return nil }
        switch event {
        case "UserPromptSubmit", "PostToolUse": state = .working
        case "PermissionRequest", "Notification": state = .waiting
        case "Stop": state = .done
        case "Interrupt": state = .stopped
        default: return nil
        }
        self.id = uuid
        self.client = client
        self.date = date
    }

    public var resume: String {
        let command = client == "codex" ? "codex resume" : "\(client) --resume"
        return "\(command) \(id.uuidString.lowercased())"
    }
}

@MainActor
public final class AgentActivity: ObservableObject {
    @Published public private(set) var sessions: [AgentSession] = []
    @Published public private(set) var usage: UsageReport?
    @Published public private(set) var refreshing = false
    @Published public private(set) var attempted = false
    public var onSignal: ((AgentSession.State) -> Void)?
    private var observer: AnyCancellable?

    public var priority: AgentSession? {
        sessions.first { $0.state == .waiting } ?? sessions.first
    }

    public init() {
        observer = DistributedNotificationCenter.default().publisher(for: Notification.Name("com.infinition.Axolotl.session"))
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, let client = notification.object as? String,
                      let id = notification.userInfo?["id"] as? String,
                      let event = notification.userInfo?["event"] as? String,
                      var session = AgentSession(client: client, id: id, event: event == "Metrics" ? "PostToolUse" : event) else { return }
                let previous = self.sessions.first { $0.id == session.id && $0.client == client }
                if event == "Metrics", let previous { session = previous }
                session.cost = notification.userInfo?["usd"] as? Double ?? previous?.cost
                session.tokens = notification.userInfo?["tokens"] as? Int ?? previous?.tokens
                session.host = notification.userInfo?["host"] as? String ?? previous?.host
                session.fiveHour = notification.userInfo?["five_hour"] as? Double ?? previous?.fiveHour
                session.sevenDay = notification.userInfo?["seven_day"] as? Double ?? previous?.sevenDay
                self.sessions = [session] + self.sessions.filter { $0.id != session.id }.prefix(19)
                if event != "Metrics", previous?.state != session.state { self.onSignal?(session.state) }
            }
    }

    public func dismiss(_ id: UUID) { sessions.removeAll { $0.id == id } }

    public func refresh() {
        guard !refreshing else { return }
        refreshing = true
        Task {
            usage = await Task.detached(priority: .utility) { UsageReport.latest() }.value
            attempted = true
            refreshing = false
        }
    }
}
