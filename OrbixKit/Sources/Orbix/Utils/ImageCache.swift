import CryptoKit
import UIKit

/// 内存 + 磁盘两级图片缓存：断网/重启后海报仍在，不再反复下载。
/// 磁盘层存 JPEG（已按展示尺寸缩过的图），总量超限时按最旧优先清理。
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()
    private let diskLimitBytes = 150 * 1024 * 1024
    private let ioQueue = DispatchQueue(label: "orbix.image-cache.io", qos: .utility)

    private var diskDirectory: URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        else { return nil }
        let directory = base.appendingPathComponent("OrbixImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private init() {
        cache.countLimit = 200
        cache.totalCostLimit = 80 * 1024 * 1024
    }

    func get(_ key: String) -> UIImage? {
        if let image = cache.object(forKey: key as NSString) { return image }
        guard let file = diskFile(for: key),
              let data = try? Data(contentsOf: file),
              let image = UIImage(data: data) else { return nil }
        storeInMemory(key, image: image)
        // 刷新访问时间，供超限清理按最旧优先
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return image
    }

    func set(_ key: String, image: UIImage) {
        storeInMemory(key, image: image)
        guard let file = diskFile(for: key) else { return }
        let limitBytes = diskLimitBytes
        ioQueue.async {
            guard let data = image.jpegData(compressionQuality: 0.85) else { return }
            try? data.write(to: file, options: .atomic)
            Self.prune(directory: file.deletingLastPathComponent(), limitBytes: limitBytes)
        }
    }

    func removeAll() {
        cache.removeAllObjects()
        if let directory = diskDirectory {
            ioQueue.async { try? FileManager.default.removeItem(at: directory) }
        }
    }

    private func storeInMemory(_ key: String, image: UIImage) {
        let pixels = image.size.width * image.scale * image.size.height * image.scale
        cache.setObject(image, forKey: key as NSString, cost: Int(pixels * 4))
    }

    private func diskFile(for key: String) -> URL? {
        let digest = SHA256.hash(data: Data(key.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return diskDirectory?.appendingPathComponent(name + ".jpg")
    }

    private static func prune(directory: URL, limitBytes: Int) {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys) else { return }
        var entries: [(url: URL, size: Int, modified: Date)] = []
        var total = 0
        for file in files {
            let values = try? file.resourceValues(forKeys: Set(keys))
            let size = values?.fileSize ?? 0
            total += size
            entries.append((file, size, values?.contentModificationDate ?? .distantPast))
        }
        guard total > limitBytes else { return }
        for entry in entries.sorted(by: { $0.modified < $1.modified }) {
            if total <= limitBytes { break }
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.size
        }
    }
}
