import CoreGraphics
import Foundation

/// Both text tracks share one bottom-aligned stack. Only move the whole stack
/// above the controls when the lower space cannot hold a readable pair.
struct SubtitleBands {
    let frame: CGRect

    init(size: CGSize, top: CGFloat, bottom: CGFloat, side: CGFloat,
         buttonsCenter: CGFloat?, buttonsHeight: CGFloat, dual: Bool) {
        let height = max(0, size.height)
        let margin = min(max(0, side), max(0, size.width * 0.3))
        let width = max(0, size.width - 2 * margin)
        var start = min(height, max(0, top))
        var end = max(start, height - max(0, bottom))
        if let center = buttonsCenter {
            let radius = max(0, buttonsHeight / 2 + 4)
            let aboveEnd = min(end, max(start, center - radius))
            let belowStart = max(start, min(end, center + radius))
            let below = end - belowStart
            if below < (dual ? 48 : 24), aboveEnd - start > below {
                end = aboveEnd
            } else {
                start = belowStart
            }
        }
        frame = CGRect(x: margin, y: start, width: width, height: end - start)
    }

    static func scale(content: CGFloat, available: CGFloat) -> CGFloat {
        min(1, max(0, available) / max(1, content))
    }
}
