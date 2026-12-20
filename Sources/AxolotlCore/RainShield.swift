import CoreGraphics

/// The height field holds the uppermost ledge in each column. The shield
/// also covers lower windows, side entries and runoff born under a window.
public struct RainShield {
    public enum Contact: Equatable {
        case clear
        case blocked
        case top(CGPoint)
    }

    private let obstacles: [CGRect]
    public let exposed: [CGRect]

    public init(bounds: CGRect, windows: [CGRect]) {
        let obstacles = windows.filter { $0.intersects(bounds) && !$0.isEmpty }
        self.obstacles = obstacles

        // Compute the complement of the union once per layout change. A
        // simple even-odd mask would reopen pixels covered by two windows.
        let clipped = obstacles.map { $0.intersection(bounds) }.sorted { $0.minX < $1.minX }
        let edges = Set([bounds.minY, bounds.maxY] + clipped.flatMap { [$0.minY, $0.maxY] }).sorted()
        var regions = [CGRect]()
        for (y, bottom) in zip(edges, edges.dropFirst()) {
            var x = bounds.minX
            for rect in clipped where rect.minY <= y && rect.maxY >= bottom {
                if rect.minX > x {
                    regions.append(CGRect(x: x, y: y, width: rect.minX - x, height: bottom - y))
                }
                x = max(x, rect.maxX)
                if x >= bounds.maxX { break }
            }
            if x < bounds.maxX {
                regions.append(CGRect(x: x, y: y, width: bounds.maxX - x, height: bottom - y))
            }
        }
        exposed = regions
    }

    /// Intersect the whole step, including fast drops crossing a corner
    /// between frames. Only impacts from above can feed a ledge.
    public func contact(from a: CGPoint, to b: CGPoint) -> Contact {
        let dx = b.x - a.x, dy = b.y - a.y
        let minX = min(a.x, b.x), maxX = max(a.x, b.x)
        let minY = min(a.y, b.y), maxY = max(a.y, b.y)
        var earliest = CGFloat.infinity
        var result = Contact.clear
        for rect in obstacles {
            if maxX < rect.minX || minX >= rect.maxX || maxY < rect.minY || minY >= rect.maxY { continue }
            if a.y > rect.minY && rect.contains(a) { return .blocked }
            let tx = dx == 0 ? -CGFloat.infinity : ((dx > 0 ? rect.minX : rect.maxX) - a.x) / dx
            let ty = dy == 0 ? -CGFloat.infinity : ((dy > 0 ? rect.minY : rect.maxY) - a.y) / dy
            let entry = max(0, tx, ty)
            guard entry <= 1, entry < earliest else { continue }
            let point = CGPoint(x: a.x + dx * entry, y: a.y + dy * entry)
            let tolerance: CGFloat = 0.0001
            guard point.x >= rect.minX - tolerance, point.x <= rect.maxX + tolerance,
                  point.y >= rect.minY - tolerance, point.y <= rect.maxY + tolerance else { continue }
            earliest = entry
            result = dy > 0 && ty >= tx && ty >= 0 ? .top(CGPoint(x: point.x, y: rect.minY)) : .blocked
        }
        return result
    }
}
