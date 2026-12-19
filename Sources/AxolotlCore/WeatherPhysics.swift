import CoreGraphics

/// Coordinates use the top-left origin of the window server.
public struct WeatherWindow: Equatable {
    public let id: UInt32
    public let frame: CGRect
    public init(id: UInt32, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

/// Each column contains a depth of snow or water on a window ledge.
/// A gap has no floor and immediately releases its contents.
public struct WeatherPhysics {
    public struct Column {
        public fileprivate(set) var owner: UInt32?
        public fileprivate(set) var top: CGFloat = .infinity
        var bottom: CGFloat = 0
        public fileprivate(set) var depth: CGFloat = 0
        public var surface: CGFloat { top - depth }
    }

    public struct Fragment {
        public var x, y, vx, vy, amount: CGFloat
        public let source: UInt32?

        public mutating func advance(_ dt: CGFloat) {
            vy = min(920, vy + 960 * dt)
            x += vx * dt
            y += vy * dt
            vx *= max(0, 1 - dt * 1.4)
        }
    }

    public let step: CGFloat = 5
    public let rain: Bool
    public private(set) var columns: [Column]
    private var windows: [UInt32: CGRect] = [:]
    private var speeds: [UInt32: CGVector] = [:]
    private var released: [Fragment] = []
    private var reverse = false

    public init(width: CGFloat, rain: Bool) {
        self.rain = rain
        columns = Array(repeating: Column(), count: max(1, Int(ceil(width / step))))
    }

    public mutating func update(_ frames: [WeatherWindow], interval: CGFloat) {
        let dt = max(0.016, interval)
        var next = Array(repeating: Column(), count: columns.count)
        var current = [UInt32: CGRect]()
        var velocity = [UInt32: CGVector]()
        for window in frames {
            let frame = window.frame
            let id = window.id
            current[id] = frame
            let old = windows[id] ?? frame
            velocity[id] = CGVector(dx: (frame.minX - old.minX) / dt, dy: (frame.minY - old.minY) / dt)
            let start = max(0, Int(ceil(frame.minX / step - 0.5)))
            let end = min(columns.count, Int(ceil(frame.maxX / step - 0.5)))
            guard start < end else { continue }
            for i in start..<end where frame.minY < next[i].top {
                next[i] = Column(owner: id, top: frame.minY, bottom: frame.maxY)
            }
        }

        for i in columns.indices {
            let old = columns[i]
            guard let id = old.owner, old.depth > 0 else { continue }
            let speed = velocity[id] ?? .zero
            let prior = speeds[id] ?? .zero
            let impulse = hypot(speed.dx - prior.dx, speed.dy - prior.dy)
            let motion = hypot(speed.dx, speed.dy)
            let shift = rain ? 0 : Int((speed.dx * dt / step).rounded())
            let j = i + shift
            let supported = next.indices.contains(j) && next[j].owner == id
            let fraction: CGFloat
            if !supported || (rain && next[j].top > old.top + 1) {
                fraction = 1
            } else if rain || motion < 1 {
                fraction = 0
            } else {
                fraction = min(1, motion / 1400 + max(0, impulse - 80) / 850)
            }
            if supported { next[j].depth += old.depth * (1 - fraction) }
            if fraction > 0 {
                let lateral = max(-460, min(460, 0.45 * prior.dx - 0.23 * speed.dx))
                release(at: i, y: old.surface, amount: old.depth * fraction, source: id,
                        vx: lateral, vy: -min(230, impulse * 0.16))
            }
        }
        windows = current
        speeds = velocity
        columns = next
    }

    private mutating func release(at i: Int, y: CGFloat, amount: CGFloat, source: UInt32?, vx: CGFloat, vy: CGFloat) {
        guard amount > 0.001 else { return }
        released.append(Fragment(x: (CGFloat(i) + 0.5) * step, y: y, vx: vx, vy: vy, amount: amount, source: source))
    }

    public mutating func takeFragments() -> [Fragment] {
        let result = released
        released.removeAll()
        return result
    }

    @discardableResult
    public mutating func deposit(x: CGFloat, from y0: CGFloat, to y1: CGFloat, amount: CGFloat,
                                 ignoring source: UInt32? = nil) -> CGFloat? {
        let i = Int(floor(x / step))
        guard columns.indices.contains(i), let owner = columns[i].owner, owner != source,
              y0 <= columns[i].top, y1 >= columns[i].surface, y1 >= y0, amount > 0 else { return nil }
        let y = columns[i].surface
        columns[i].depth += amount
        return y
    }

    // Level each connected horizontal shelf once. Open edges shed a fraction
    // of the film per second, while a basin spills over its lowest lip.
    private mutating func settleRain(dt: CGFloat) {
        var i = 0
        while i < columns.count {
            defer { i += 1 }
            let start = i
            let floor = columns[i]
            guard floor.owner != nil else { continue }
            var volume = floor.depth
            while i + 1 < columns.count, columns[i + 1].top == floor.top {
                i += 1
                volume += columns[i].depth
            }
            guard volume > 0 else { continue }
            func capacity(_ edge: Int) -> CGFloat {
                guard columns.indices.contains(edge), columns[edge].bottom >= floor.top else { return 0 }
                return max(0, floor.top - columns[edge].top)
            }
            let left = capacity(start - 1), right = capacity(i + 1)
            let count = CGFloat(i - start + 1)
            let limit = min(left, right, floor.top)
            let excess = max(0, volume - limit * count)
            let runoff = excess * (1 - exp(-dt * (limit > 0 ? 8 : 3.2)))
            let depth = (volume - runoff) / count
            for index in start...i { columns[index].depth = depth }
            if runoff > 0.003 {
                for direction in [-1, 1] {
                    guard (direction < 0 ? left : right) == limit else { continue }
                    var edge = direction < 0 ? start : i
                    if limit > 0 {
                        while columns.indices.contains(edge + direction),
                              columns[edge + direction].top == floor.top - limit { edge += direction }
                    }
                    release(at: edge + direction, y: floor.top - depth, amount: runoff / (left == right ? 2 : 1),
                            source: columns[edge].owner, vx: CGFloat(direction) * 18, vy: 26)
                }
            }
        }
    }

    public mutating func settle(dt: CGFloat) {
        guard dt > 0 else { return }
        if rain { settleRain(dt: dt); return }
        guard columns.contains(where: { $0.depth > 0 }) else { return }
        let passes = 2
        let factor = min(0.49, max(0, dt * 6))
        for _ in 0..<passes {
            reverse.toggle()
            for index in 1..<columns.count {
                let i = reverse ? columns.count - index : index
                let left = columns[i - 1], right = columns[i]
                if left.depth == 0 && right.depth == 0 { continue }
                if (right.bottom < left.top || left.bottom < right.top) && right.owner != nil && left.owner != nil {
                    drain(from: i, direction: -1, factor: factor)
                    drain(from: i - 1, direction: 1, factor: factor)
                } else if left.surface < right.surface { flow(from: i - 1, to: i, factor: factor) }
                else { flow(from: i, to: i - 1, factor: factor) }
            }
            drain(from: 0, direction: -1, factor: factor)
            drain(from: columns.count - 1, direction: 1, factor: factor)
        }
        for i in columns.indices where columns[i].depth > 0 {
            let cell = columns[i]
            let limit = min(36, max(0, cell.top))
            if cell.depth > limit {
                columns[i].depth = limit
                release(at: i, y: cell.surface, amount: cell.depth - limit, source: cell.owner,
                        vx: i.isMultiple(of: 2) ? 38 : -38, vy: 15)
            }
        }
    }

    private mutating func drain(from i: Int, direction: Int, factor: CGFloat) {
        let a = columns[i]
        let amount = max(0, a.depth - 3) * factor
        guard amount > 0.01 else { return }
        columns[i].depth -= amount
        release(at: i + direction, y: a.surface, amount: amount, source: a.owner, vx: CGFloat(direction) * 24, vy: 35)
    }

    private mutating func flow(from i: Int, to j: Int, factor: CGFloat) {
        let a = columns[i], b = columns[j]
        guard a.depth > 0 else { return }
        let gap = b.owner == nil || b.top > a.top + step || b.bottom < a.top
        if gap {
            drain(from: i, direction: j - i, factor: factor)
        } else {
            let excess = b.surface - a.surface - 3.2
            guard excess > 0.001 else { return }
            let amount = min(a.depth, excess * factor)
            columns[i].depth -= amount
            columns[j].depth += amount
        }
    }
}
