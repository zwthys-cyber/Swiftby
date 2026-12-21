import Foundation

typealias Policy = PlayerPanPolicy
func route(_ x: CGFloat, _ dx: CGFloat, _ dy: CGFloat, controls: Bool = false, zoom: Bool = false) -> Policy.Route? {
    Policy.route(origin: CGPoint(x: x, y: 180), size: CGSize(width: 800, height: 360),
                 delta: CGPoint(x: dx, y: dy), zoomed: zoom, controls: controls, hasPanel: true)
}

for visible in [false, true] {
    for dy: CGFloat in [-15, 15] {
        precondition(route(140, 3, dy, controls: visible) == .left)
        precondition(route(660, -3, dy, controls: visible) == .right)
    }
}
precondition(route(140, 3, 4) == nil)
precondition(route(140, 9, 10) == nil)
precondition(route(140, 16, 19) == .left)
precondition(route(140, -20, 4) == .horizontal)
precondition(route(3, 1, 14) == .ignored)
precondition(route(400, 1, -20, controls: true) == .panel)
precondition(route(400, 1, 20, zoom: true) == .zoom)
precondition(route(650, 1, 20, zoom: true) == .right)
precondition(route(100, 1, -20, zoom: true) == .left)
precondition(Policy.level(start: 0, travel: 220, extent: 400) > 0.999)
precondition(Policy.level(start: 0.5, travel: -500, extent: 400) == 0)
precondition(Policy.level(start: 0.5, travel: 500, extent: 400) == 1)
precondition(Policy.tapZone(x: 100, width: 800) == .left)
precondition(Policy.tapZone(x: 400, width: 800) == .center)
precondition(Policy.tapZone(x: 700, width: 800) == .right)
print("Player gesture routing and level checks passed")

precondition(HDRSignalCheck.suspicious(codec: "H264", depth: 8, hdr: true, dolbyVisionProfile: 8))
precondition(HDRSignalCheck.suspicious(codec: "avc1", depth: nil, hdr: false, dolbyVisionProfile: 8))
precondition(!HDRSignalCheck.suspicious(codec: "HEVC", depth: 10, hdr: true, dolbyVisionProfile: 8))
precondition(!HDRSignalCheck.suspicious(codec: "H264", depth: 8, hdr: false, dolbyVisionProfile: nil))
precondition(!HDRSignalCheck.suspicious(codec: nil, depth: nil, hdr: false, dolbyVisionProfile: nil))
print("HDR metadata checks passed")

precondition(SubtitleLanguageName.chinese(code: "chi", title: "Simplified", fallback: nil) == "简体中文")
precondition(SubtitleLanguageName.chinese(code: "zho", title: "Traditional", fallback: nil) == "繁体中文")
precondition(SubtitleLanguageName.chinese(code: "eng", title: "SDH", fallback: nil) == "英语")
precondition(SubtitleLanguageName.chinese(code: "spa", title: "Latin American", fallback: nil) == "西班牙语（拉美）")
precondition(SubtitleLanguageName.chinese(code: "spa", title: "Castilian", fallback: nil) == "西班牙语（西班牙）")
precondition(SubtitleLanguageName.chinese(code: "fre", title: nil, fallback: nil).contains("法"))
