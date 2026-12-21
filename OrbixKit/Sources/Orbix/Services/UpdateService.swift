import Foundation

actor UpdateService {
    static let shared = UpdateService()
    private init() {}

    private let session = URLSession(configuration: .ephemeral)
    private let repo = "zwthys-cyber/Swiftby"

    /// - Parameter force: 用户手动触发时传 true，跳过 30 分钟缓存直接请求
    func check(force: Bool = false) async -> UpdateCheck {
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0

        if !force,
           let lastCheck = PersistenceService.shared.lastUpdateCheckTime,
           Date().timeIntervalSince(lastCheck) < UpdateConstants.checkCacheInterval,
           let data = UserDefaults.standard.data(forKey: "cached_release_swiftby"),
           let release = try? JSONDecoder().decode(AppRelease.self, from: data) {
            return result(for: release, currentVersion: currentVersion, currentBuild: currentBuild)
        }

        do {
            guard let release = try await fetchLatest() else {
                UserDefaults.standard.removeObject(forKey: "cached_release_swiftby")
                PersistenceService.shared.lastUpdateCheckTime = Date()
                return .upToDate(currentVersion)
            }

            PersistenceService.shared.lastUpdateCheckTime = Date()
            PersistenceService.shared.cachedUpdateTag = release.tag
            return result(for: release, currentVersion: currentVersion, currentBuild: currentBuild)
        } catch {
            return .failed(currentVersion, error: error.localizedDescription)
        }
    }

    private func result(for release: AppRelease, currentVersion: String, currentBuild: Int) -> UpdateCheck {
        let newer = UpdateVersion.isNewer(remoteVersion: release.version,
                                          remoteBuild: release.buildNumber,
                                          currentVersion: currentVersion,
                                          currentBuild: currentBuild)
        guard newer else { return .upToDate(currentVersion) }
        // Release 已发布但安装包还没传完（或被删）时不要给出下载入口
        guard release.ipaUrl != nil else {
            return .failed(currentVersion, error: UpdateError.noIpaUrl.localizedDescription)
        }
        return .available(currentVersion, release: release)
    }

    private func fetchLatest() async throws -> AppRelease? {
        // CI 发布的正式版 Release（非 prerelease），releases/latest 可见
        let urlStr = "https://api.github.com/repos/\(repo)/releases/latest"
        guard let url = URL(string: urlStr) else { return nil }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: req)

        guard let httpResp = response as? HTTPURLResponse else { return nil }
        if httpResp.statusCode == 404 { return nil }
        guard httpResp.statusCode == 200 else {
            throw UpdateError.fetchFailed("HTTP \(httpResp.statusCode)")
        }

        let release = try JSONDecoder().decode(AppRelease.self, from: data)
        UserDefaults.standard.set(data, forKey: "cached_release_swiftby")
        return release
    }

    /// 下载 IPA 并在交付分享/安装前校验 SHA256（对照 Release 的 SHA256SUMS）。
    /// 校验不通过或缺少校验文件时抛错且不保留文件，绝不把未校验的包交给安装流程。
    func downloadIpa(_ release: AppRelease, progressHandler: ((Double) -> Void)? = nil) async throws -> URL {
        guard let ipaUrlStr = release.ipaUrl, let ipaUrl = URL(string: ipaUrlStr) else {
            throw UpdateError.noIpaUrl
        }
        guard let sumsUrlStr = release.sha256SumsUrl, let sumsUrl = URL(string: sumsUrlStr) else {
            throw UpdateError.missingChecksum
        }

        // 先取校验文件：拿不到/解析不出期望哈希就直接失败，不浪费流量下大包
        let (sumsData, sumsResponse) = try await session.data(for: URLRequest(url: sumsUrl))
        guard let sumsHttp = sumsResponse as? HTTPURLResponse, sumsHttp.statusCode == 200,
              let sumsText = String(data: sumsData, encoding: .utf8),
              let expectedHash = SHA256Verifier.expectedHash(inSums: sumsText, fileName: release.ipaName)
        else {
            throw UpdateError.missingChecksum
        }

        let tempDir = FileManager.default.temporaryDirectory
        let destUrl = tempDir.appendingPathComponent("Orbix-\(release.version).ipa")

        progressHandler?(0)
        // URLSession writes to a temporary file; no per-byte main-thread tasks or whole-IPA buffer.
        let delegate = UpdateDownloadProgress(onProgress: progressHandler)
        let (temporaryURL, response) = try await session.download(for: URLRequest(url: ipaUrl), delegate: delegate)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw UpdateError.downloadFailed
        }
        let size = (try FileManager.default.attributesOfItem(atPath: temporaryURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        if let expected = release.ipaSize, expected > 0, size != expected {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw UpdateError.downloadFailed
        }
        let verified = (try? SHA256Verifier.verify(fileAt: temporaryURL, expectedHash: expectedHash)) ?? false
        guard verified else {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw UpdateError.checksumMismatch
        }
        if FileManager.default.fileExists(atPath: destUrl.path) { try FileManager.default.removeItem(at: destUrl) }
        try FileManager.default.moveItem(at: temporaryURL, to: destUrl)
        progressHandler?(1)
        return destUrl
    }
}

enum UpdateError: LocalizedError {
    case noIpaUrl
    case downloadFailed
    case fetchFailed(String)
    case missingChecksum
    case checksumMismatch

    var errorDescription: String? {
        switch self {
        case .noIpaUrl:
            return String(localized: "最新版本暂无安装包，请稍后再试", bundle: .module, comment: "No IPA in release")
        case .downloadFailed:
            return String(localized: "下载失败，请检查网络后重试", bundle: .module, comment: "Download failed")
        case .fetchFailed(let msg):
            return String(format: String(localized: "检查更新失败：%@", bundle: .module, comment: "Update check failed"), msg)
        case .missingChecksum:
            return String(localized: "发布中缺少 SHA256 校验文件，已取消下载", bundle: .module, comment: "Missing SHA256SUMS")
        case .checksumMismatch:
            return String(localized: "安装包校验失败（SHA256 不一致），已取消安装，请重新下载", bundle: .module, comment: "Checksum mismatch")
        }
    }
}
