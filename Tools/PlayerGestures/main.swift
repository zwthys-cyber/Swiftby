import CoreGraphics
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

let listing = #"<div class="view-text"><a href='/a/abc123'>Example 2026</a></div><span>简体</span><span>双语</span><span>SRT</span>"#
let hits = try SubHDListing.parse(listing + listing + #"<div class="view-text"><a href='https://example.com'>Fake</a></div><span>简体</span>"#)
precondition(hits.count == 1 && hits[0].tags == ["简体", "双语", "SRT"])
precondition(hits[0].url.absoluteString == "https://subhd.tv/a/abc123")
precondition(SubHDListing.searchURL(title: "The Odyssey", year: 2026)?.absoluteString == "https://subhd.tv/search/The%20Odyssey%202026")

for size in [CGSize(width: 375, height: 812), CGSize(width: 844, height: 390), CGSize(width: 160, height: 90)] {
    let bands = SubtitleBands(size: size, top: 8, bottom: 16, side: 10, buttonsCenter: nil, buttonsHeight: 0, dual: true)
    precondition(bands.frame.minY == 8 && bands.frame.maxY == size.height - 16)
    precondition(bands.frame.minX == 10 && bands.frame.width == size.width - 20)
    for content: CGFloat in [20, 65, 160, 320] {
        let scale = SubtitleBands.scale(content: content, available: bands.frame.height)
        precondition(scale > 0 && scale <= 1 && content * scale <= bands.frame.height + 0.001)
    }
}
for bottom: CGFloat in [90, 150] {
    let bands = SubtitleBands(size: CGSize(width: 844, height: 390), top: 64, bottom: bottom,
                              side: 44, buttonsCenter: 195, buttonsHeight: 92, dual: true)
    precondition(bands.frame.maxY == (bottom == 90 ? 300 : 145))
    precondition(bands.frame.minY >= 245 || bands.frame.maxY <= 145)
    precondition(bands.frame.height >= 48)
}
let single = SubtitleBands(size: CGSize(width: 375, height: 812), top: 50, bottom: 36, side: 20,
                           buttonsCenter: nil, buttonsHeight: 0, dual: false)
precondition(single.frame.height == 726)
print("Subtitle layout and web listing checks passed")

precondition(Policy.volumeThumbOffset(level: 0, width: 109) == 0)
precondition(Policy.volumeThumbOffset(level: 0.25, width: 109) == 25)
precondition(Policy.volumeThumbOffset(level: 1, width: 109) == 100)
precondition(Policy.volumeThumbOffset(level: 1, width: 4) == 0)
