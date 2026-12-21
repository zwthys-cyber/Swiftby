import SwiftUI
import UIKit

/// 带磁盘缓存的远程图（替代裸 AsyncImage）：命中缓存直接显示，
/// 断网重开仍有海报；TMDB 海报自动取合适尺寸而非原图。
struct CachedRemoteImage: View {
    let url: URL?
    var targetWidth: Int = 500
    var contentMode: ContentMode = .fill
    var onLoadFailure: (() -> Void)?

    @State private var image: UIImage?
    @State private var failed = false

    private var sizedURL: URL? { PosterURL.sized(url, targetWidth: targetWidth) }
    private var cacheKey: String { sizedURL?.absoluteString ?? "none" }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    Image(systemName: "film")
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .task(id: cacheKey) {
            image = nil
            failed = false
            guard let sizedURL else { return }
            if let cached = ImageCache.shared.get(cacheKey) {
                image = cached
                return
            }
            do {
                let (data, response) = try await URLSession.shared.data(from: sizedURL)
                try Task.checkCancellation()
                guard let response = response as? HTTPURLResponse,
                      (200...299).contains(response.statusCode),
                      let downloaded = UIImage(data: data) else {
                    markFailed()
                    return
                }
                ImageCache.shared.set(cacheKey, image: downloaded)
                image = downloaded
            } catch {
                if !Task.isCancelled { markFailed() }
            }
        }
    }

    private func markFailed() {
        guard !failed else { return }
        failed = true
        onLoadFailure?()
    }
}
