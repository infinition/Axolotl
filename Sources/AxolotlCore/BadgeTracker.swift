/// Acknowledging an app only changes its presentation in the notch.
public struct BadgeTracker {
    private var current = [String: String]()
    private var acknowledged = [String: String]()

    public init() {}

    public mutating func acknowledge(_ app: String) {
        acknowledged[app] = current[app]
    }

    public mutating func visible(_ badges: [String: String], active: String?) -> [String: String] {
        current = badges
        acknowledged = acknowledged.filter { badges[$0.key] != nil }
        if let active { acknowledge(active) }
        var result = badges
        for (app, value) in badges {
            guard let previous = acknowledged[app] else { continue }
            if value == previous || (Int(value) ?? 0) <= (Int(previous) ?? 0) {
                acknowledged[app] = value
                result[app] = nil
            } else {
                acknowledged[app] = nil
            }
        }
        return result
    }
}
