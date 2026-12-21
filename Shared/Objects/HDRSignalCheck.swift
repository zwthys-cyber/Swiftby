import Foundation

/// Validate like-for-like metadata only. A transcoded decoder stream may
/// legitimately differ from the library's source track.
enum HDRSignalCheck {
    static func suspicious(codec: String?, depth: Int?, hdr: Bool, dolbyVisionProfile: Int?) -> Bool {
        if let depth, depth > 0, depth < 10, hdr || dolbyVisionProfile != nil { return true }
        let avc = ["h264", "h.264", "avc", "avc1"].contains(codec?.lowercased() ?? "")
        return avc && dolbyVisionProfile == 8
    }
}
