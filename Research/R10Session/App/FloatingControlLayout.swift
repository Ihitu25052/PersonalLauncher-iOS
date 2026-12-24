import Foundation

// Geometry only; independent of app session and camera lifecycle.
struct FloatingControlLayout {
    static let diameter: CGFloat = 44
    static let margin: CGFloat = 10
    static func center(in size: CGSize, anchor: CGPoint) -> CGPoint {
        let inset = diameter / 2 + margin
        let dx = max(0, size.width - 2 * inset)
        let dy = max(0, size.height - 2 * inset)
        return CGPoint(x: min(inset, size.width / 2) + dx * min(1, max(0, anchor.x)),
                       y: min(inset, size.height / 2) + dy * min(1, max(0, anchor.y)))
    }
    static func snappedAnchor(in size: CGSize, point: CGPoint) -> CGPoint {
        let inset = diameter / 2 + margin
        let dy = max(0, size.height - 2 * inset)
        let y = dy > 0 ? min(1, max(0, (point.y - inset) / dy)) : 0.5
        return CGPoint(x: point.x < size.width / 2 ? 0 : 1, y: y)
    }
    static func bounded(in size: CGSize, point: CGPoint) -> CGPoint {
        let inset = diameter / 2 + margin
        let x = min(inset, size.width / 2), y = min(inset, size.height / 2)
        return CGPoint(x: min(max(point.x, x), size.width - x), y: min(max(point.y, y), size.height - y))
    }
}
