import CryptoKit
import Foundation

/// 版本比较：先比营销版本（逐段数字），相同再比构建号。
///
/// CI 版本方案：`MARKETING_VERSION = 2.0.<run_number>`，
/// `CURRENT_PROJECT_VERSION = <run_number>`，Release tag 为 `v2.0.<run_number>`。
/// 因此远端构建号可由 tag 的第三段推出（见 `AppRelease.buildNumber`），
/// 本地构建号取 `CFBundleVersion`。旧版（2.0.0）只比短版本号也能看到更新。
enum UpdateVersion {
    /// 解析 "v2.0.25" / "2.0" 为数字段；非数字后缀（如 "-beta"）截断，空段按 0。
    static func components(of version: String) -> [Int] {
        var text = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        if let cut = text.firstIndex(where: { $0 == "-" || $0 == "+" }) {
            text = String(text[..<cut])
        }
        guard !text.isEmpty else { return [] }
        return text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
    }

    static func compare(remoteVersion: String, remoteBuild: Int?,
                        currentVersion: String, currentBuild: Int) -> ComparisonResult {
        let remote = components(of: remoteVersion)
        let current = components(of: currentVersion)
        for index in 0..<max(remote.count, current.count) {
            let r = index < remote.count ? remote[index] : 0
            let c = index < current.count ? current[index] : 0
            if r != c { return r > c ? .orderedDescending : .orderedAscending }
        }
        // 营销版本相同：构建号大者新；远端无构建号信息时视为相同，不提示更新。
        guard let remoteBuild else { return .orderedSame }
        if remoteBuild == currentBuild { return .orderedSame }
        return remoteBuild > currentBuild ? .orderedDescending : .orderedAscending
    }

    static func isNewer(remoteVersion: String, remoteBuild: Int?,
                        currentVersion: String, currentBuild: Int) -> Bool {
        compare(remoteVersion: remoteVersion, remoteBuild: remoteBuild,
                currentVersion: currentVersion, currentBuild: currentBuild) == .orderedDescending
    }
}

/// SHA256SUMS 解析与校验（纯逻辑，可单测）。
enum SHA256Verifier {
    /// 从 `shasum -a 256` 格式文本中取出目标文件的期望哈希（小写十六进制）。
    /// 行格式：`<64位十六进制>  <文件名>`（二进制模式文件名前可带 `*`）。
    /// 未指定文件名或找不到对应行时，若全文只有一条有效记录则用它，否则返回 nil。
    static func expectedHash(inSums text: String, fileName: String?) -> String? {
        var entries: [(hash: String, name: String)] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            let hash = first.lowercased()
            guard hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) else { continue }
            var name = parts.count > 1 ? String(parts[1]) : ""
            if name.hasPrefix("*") { name.removeFirst() }
            // 只比文件名部分，容忍路径前缀
            name = (name as NSString).lastPathComponent
            entries.append((hash, name))
        }
        if let fileName, let match = entries.first(where: { $0.name == fileName }) {
            return match.hash
        }
        return entries.count == 1 ? entries[0].hash : nil
    }

    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 流式计算文件哈希，避免把整个 IPA 读进内存。
    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func verify(data: Data, expectedHash: String) -> Bool {
        sha256Hex(of: data) == expectedHash.lowercased()
    }

    static func verify(fileAt url: URL, expectedHash: String) throws -> Bool {
        try sha256Hex(ofFileAt: url) == expectedHash.lowercased()
    }
}
