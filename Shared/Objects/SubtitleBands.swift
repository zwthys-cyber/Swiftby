import Foundation

/// Distinct rectangles for live text. The lower band belongs to the primary track.
struct SubtitleBands {
    let upper: CGRect
    let lower: CGRect

    init(size: CGSize, top: CGFloat, bottom: CGFloat, side: CGFloat,
         buttonsCenter: CGFloat?, buttonsHeight: CGFloat, dual: Bool) {
        let height = max(0, size.height)
        let margin = min(max(0, side), max(0, size.width * 0.3))
        let width = max(0, size.width - 2 * margin)
        let start = min(height, max(0, top))
        let end = max(start, height - max(0, bottom))
        let center = min(end, max(start, buttonsCenter ?? (start + end) / 2))
        let radius = buttonsCenter == nil ? min(6, (end - start) / 2) : max(0, buttonsHeight / 2 + 4)
        var upperEnd = max(start, center - radius)
        var lowerStart = dual || buttonsCenter != nil ? min(end, center + radius) : start
        var lowerEnd = end
        var upperStart = start
        // A raised panel can leave almost no room below the transport buttons.
        if buttonsCenter != nil, min(upperEnd - start, end - lowerStart) < 24 {
            let above = upperEnd - start
            let below = end - lowerStart
            if dual, max(above, below) > 2 * min(above, below) + 12 {
                if above > below { lowerEnd = upperEnd } else { upperStart = lowerStart }
                let middle = (upperStart + lowerEnd) / 2
                upperEnd = middle - 6
                lowerStart = middle + 6
            } else if !dual, below < 24, above > below {
                lowerStart = start
                lowerEnd = upperEnd
            }
        }
        upper = CGRect(x: margin, y: upperStart, width: width, height: dual ? upperEnd - upperStart : 0)
        lower = CGRect(x: margin, y: lowerStart, width: width, height: lowerEnd - lowerStart)
    }
}
