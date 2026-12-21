import Foundation

/// Decide once per drag. A diagonal start gets a little more travel to resolve.
enum PlayerPanPolicy {
    enum TapZone { case left, center, right }

    static func tapZone(x: CGFloat, width: CGFloat) -> TapZone {
        if x < width * 0.35 { return .left }
        if x > width * 0.65 { return .right }
        return .center
    }

    enum Route: Equatable {
        case left, right, horizontal, zoom, panel, ignored
    }

    static func route(
        origin: CGPoint, size: CGSize, delta: CGPoint,
        zoomed: Bool, controls: Bool, hasPanel: Bool
    ) -> Route? {
        guard size.width > 0, size.height > 0,
              origin.x >= 12, origin.x <= size.width - 12,
              origin.y >= 10, origin.y <= size.height - 16 else { return .ignored }
        let x = abs(delta.x)
        let y = abs(delta.y)
        let distance = max(x, y)
        guard distance >= 8, distance >= 18 || distance >= min(x, y) * 1.25 else { return nil }
        let fraction = origin.x / size.width
        if zoomed && (x > y || (0.3...0.7).contains(fraction)) { return .zoom }
        if x > y { return .horizontal }
        // Leave a narrow central pull-up handle for the existing supplements.
        if controls && hasPanel && delta.y < 0 && abs(fraction - 0.5) < 0.055 { return .panel }
        return fraction < 0.5 ? .left : .right
    }

    static func volumeThumbOffset(level: CGFloat, width: CGFloat) -> CGFloat {
        max(0, width - 9) * min(1, max(0, level))
    }

    static func level(start: CGFloat, travel: CGFloat, extent: CGFloat) -> CGFloat {
        let range = min(420, max(140, extent * 0.55))
        return min(1, max(0, start + travel / range))
    }
}
