import SwiftUI
import UserNotifications

struct SettingsView: View {
    let onLogout: () -> Void
    /// 分段保活后重新可见时刷新服务器/集成状态
    var isActive: Bool = true

    @State private var appVersion: String = ""
    @State private var buildNumber: String = ""
    @State private var serverName: String = ""
    @State private var serverURL: String = ""
    @State private var serverVersion: String = ""
    @State private var username: String = ""
    @State private var serverOnline: Bool?
    @State private var serverHttps: Bool = false

    @State private var radarrStatus: IntegrationStatus = .notConfigured
    @State private var prowlarrStatus: IntegrationStatus = .notConfigured
    @State private var sonarrStatus: IntegrationStatus = .notConfigured
    @State private var notificationsEnabled = CompletionNotificationStore.isEnabled
    @State private var notificationAuth: UNAuthorizationStatus = .notDetermined
    @State private var isCheckingCompletions = false

    private enum IntegrationStatus: Equatable {
        case notConfigured
        case checking
        case connected
        case failed

        var label: String {
            switch self {
            case .notConfigured: return String(localized: "未配置", bundle: .module, comment: "Not configured")
            case .checking: return String(localized: "连接中", bundle: .module, comment: "Connecting")
            case .connected: return String(localized: "已连接", bundle: .module, comment: "Connected")
            case .failed: return String(localized: "未连接", bundle: .module, comment: "Not connected")
            }
        }

        var color: Color {
            switch self {
            case .connected: return .green
            case .checking: return .orange
            case .failed: return .red
            case .notConfigured: return .secondary
            }
        }
    }

    @State private var updateCheck: UpdateCheck?
    @State private var isCheckingUpdate = false
    @State private var isDownloading = false
    @State private var downloadProgress: Double = 0
    @State private var downloadError: String?

    @EnvironmentObject private var appLock: AppLockService

    var body: some View {
        NavigationStack {
            List {
                serverProfileSection

                Section(String(localized: "集成", bundle: .module, comment: "Integrations")) {
                    NavigationLink {
                        RadarrSettingsView()
                    } label: {
                        HStack {
                            Label {
                                Text("Radarr")
                            } icon: {
                                Image(systemName: "film.stack")
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(radarrStatus.color)
                                    .frame(width: 8, height: 8)
                                Text(radarrStatus.label)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    NavigationLink {
                        RadarrQueueHistoryView()
                    } label: {
                        Label {
                            Text(String(localized: "Radarr 队列与历史", bundle: .module, comment: "Radarr queue and history"))
                        } icon: {
                            Image(systemName: "list.bullet.rectangle")
                                .foregroundStyle(.orange)
                        }
                    }
                    NavigationLink {
                        SonarrSettingsView()
                    } label: {
                        HStack {
                            Label {
                                Text("Sonarr")
                            } icon: {
                                Image(systemName: "tv")
                                    .foregroundStyle(.blue)
                            }
                            Spacer()
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(sonarrStatus.color)
                                    .frame(width: 8, height: 8)
                                Text(sonarrStatus.label)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    NavigationLink {
                        ProwlarrSettingsView()
                    } label: {
                        HStack {
                            Label {
                                Text("Prowlarr")
                            } icon: {
                                Image(systemName: "magnifyingglass.circle")
                                    .foregroundStyle(.purple)
                            }
                            Spacer()
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(prowlarrStatus.color)
                                    .frame(width: 8, height: 8)
                                Text(prowlarrStatus.label)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                }

                Section {
                    Label {
                        Text(String(localized: "播放、字幕与手势选项在 Jellyfin 侧设置：首页右上角头像 → 自定义 → 视频播放器。", bundle: .module, comment: "Playback subtitle settings hint"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: "play.rectangle")
                            .foregroundStyle(.blue)
                    }
                } header: {
                    Text(String(localized: "播放与字幕", bundle: .module, comment: "Playback and subtitles"))
                }

                Section(String(localized: "通知", bundle: .module, comment: "Notifications")) {
                    Toggle(String(localized: "下载完成通知", bundle: .module, comment: "Download completion notifications"),
                           isOn: $notificationsEnabled)
                        .onChange(of: notificationsEnabled) { _, enabled in
                            setNotificationsEnabled(enabled)
                        }
                    if notificationsEnabled {
                        if notificationAuth == .denied {
                            Label(String(localized: "系统通知权限未开启，请到 iOS 设置 → 通知中允许本 App 发送通知。", bundle: .module,
                                         comment: "Notification permission denied hint"),
                                  systemImage: "bell.slash")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                        Button {
                            checkCompletionsNow()
                        } label: {
                            HStack {
                                Text(String(localized: "立即检查完成情况", bundle: .module, comment: "Check completions now"))
                                Spacer()
                                if isCheckingCompletions { ProgressView().controlSize(.small) }
                            }
                        }
                        .disabled(isCheckingCompletions)
                    }
                    Text(String(localized: "开启后，App 会在后台定期检查 qBittorrent 已完成种子与 Radarr 入库记录并发送本地通知。后台检查由 iOS 按使用习惯调度，间隔不保证（可能延迟数十分钟到数小时）；关闭系统「后台 App 刷新」或强杀 App 后不会运行。打开 App 时也会立即检查。", bundle: .module,
                                comment: "Completion notification limits"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if appLock.isDeviceSupported {
                    Section(String(localized: "安全", bundle: .module, comment: "Security")) {
                        appLockToggle
                    }
                }

                Section(String(localized: "更新", bundle: .module, comment: "Update")) {
                    updateRow
                    if let release = updateCheck?.latest {
                        releaseRow(release)
                    }
                    if isDownloading {
                        downloadRow
                    }
                }

                Section(String(localized: "关于", bundle: .module, comment: "About")) {
                    LabeledContent(String(localized: "版本", bundle: .module, comment: "Version")) {
                        Text(appVersion).monospacedDigit()
                    }
                    LabeledContent(String(localized: "构建号", bundle: .module, comment: "Build")) {
                        Text(buildNumber).monospacedDigit()
                    }
                }

                Section {
                    Button(role: .destructive) {
                        logout()
                    } label: {
                        Label(OrbixStrings.btnSwitchServer, systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(OrbixStrings.navSettings)
            .alert(String(localized: "下载更新失败", bundle: .module, comment: "Update download failed"),
                   isPresented: Binding(get: { downloadError != nil },
                                        set: { if !$0 { downloadError = nil } })) {
                Button(String(localized: "好", bundle: .module, comment: "OK"), role: .cancel) {}
            } message: {
                Text(downloadError ?? "")
            }
            .onAppear { loadInfo() }
            .onChange(of: isActive) { _, active in
                if active { loadInfo() }
            }
        }
    }

    // MARK: - Server Profile

    private var serverProfileSection: some View {
        Section {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 48, height: 48)
                    Text(String(serverName.prefix(1).uppercased()))
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(serverName)
                            .font(.headline)
                        if serverHttps {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.green)
                                .accessibilityLabel(String(localized: "已启用 HTTPS", bundle: .module, comment: "HTTPS enabled"))
                        }
                    }

                    HStack(spacing: 4) {
                        Circle()
                            .fill(serverOnline == true ? Color.green : (serverOnline == false ? Color.red : Color(.tertiaryLabel)))
                            .frame(width: 7, height: 7)
                        Text(serverOnline == true ? String(localized: "在线", bundle: .module, comment: "Online") :
                                serverOnline == false ? String(localized: "离线", bundle: .module, comment: "Offline") :
                                String(localized: "检测中…", bundle: .module, comment: "Checking"))
                            .font(.footnote)
                            .foregroundStyle(serverOnline == true ? Color.green : Color.secondary)
                    }
                }

                Spacer()
            }
            .padding(.vertical, 4)

            LabeledContent(OrbixStrings.sectionAddress) {
                Text(serverURL)
                    .font(.system(.subheadline, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !serverVersion.isEmpty {
                LabeledContent(OrbixStrings.miscQBVersion) {
                    Text(serverVersion)
                        .font(.system(.subheadline, design: .monospaced))
                }
            }
            LabeledContent(OrbixStrings.sectionUser, value: username)
        }
        .contextMenu {
            if !serverURL.isEmpty {
                Button {
                    UIPasteboard.general.string = serverURL
                } label: {
                    Label(String(localized: "复制地址", bundle: .module, comment: "Copy address"), systemImage: "doc.on.doc")
                }
            }
            Button(role: .destructive) {
                logout()
            } label: {
                Label(OrbixStrings.btnSwitchServer, systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
    }

    // MARK: - Security
    private var appLockToggle: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(String(localized: "应用锁", bundle: .module, comment: "App lock"), isOn: $appLock.isEnabled)

            if appLock.isEnabled {
                Picker(String(localized: "锁定宽限", bundle: .module, comment: "Lock grace period"),
                       selection: $appLock.grace) {
                    ForEach(AppLockGrace.allCases) { grace in
                        Text(grace.label).tag(grace)
                    }
                }
                Text(String(localized: "只锁定发现与下载页，Jellyfin 首页与播放不受影响；切到后台超过宽限后需重新验证。", bundle: .module,
                            comment: "App lock scope hint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Update
    private var updateRow: some View {
        Button {
            checkUpdate()
        } label: {
            HStack(spacing: 12) {
                Group {
                    if isCheckingUpdate {
                        ProgressView()
                    } else if let check = updateCheck, check.latest != nil {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.orange)
                    } else if updateCheck?.error != nil {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.red)
                    } else if updateCheck != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(updateStatusText)
                        .foregroundStyle(.primary)
                    if let detail = updateStatusDetail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .disabled(isCheckingUpdate)
    }

    private var updateStatusText: String {
        if isCheckingUpdate { return OrbixStrings.btnCheckUpdate }
        if updateCheck?.latest != nil { return OrbixStrings.miscUpdateAvailable }
        if updateCheck?.error != nil { return OrbixStrings.btnRetry }
        if updateCheck != nil { return OrbixStrings.btnCheckUpdate }
        return OrbixStrings.btnCheckUpdate
    }

    private var updateStatusDetail: String? {
        if isCheckingUpdate { return nil }
        if updateCheck?.latest != nil { return nil }
        if let error = updateCheck?.error { return error }
        if updateCheck != nil { return OrbixStrings.msgUpToDate }
        return nil
    }

    private func releaseRow(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(release.version)
                    .font(.headline)
                Spacer()
                if let size = release.ipaSize {
                    Text(formatBytes(size))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(.secondarySystemFill), in: Capsule())
                }
            }

            let cleanNotes = release.notes
                .replacingOccurrences(of: "\\[[^\\]]+\\]\\([^)]+\\)", with: "", options: .regularExpression)
                .replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanNotes.isEmpty {
                Text(cleanNotes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Button {
                downloadUpdate(release)
            } label: {
                Text(isDownloading ? OrbixStrings.msgDownloadingDot : OrbixStrings.btnDownloadInstall)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isDownloading)
        }
        .padding(.vertical, 4)
    }

    private var downloadRow: some View {
        VStack(spacing: 6) {
            ProgressView(value: downloadProgress)
                .animation(.easeOut(duration: 0.3), value: downloadProgress)
            Text("\(min(99, Int(downloadProgress * 100)))%")
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Data
    private func setNotificationsEnabled(_ enabled: Bool) {
        CompletionNotificationStore.isEnabled = enabled
        guard enabled else { return }
        Task {
            _ = await CompletionChecker.requestPermission()
            let status = await CompletionChecker.authorizationStatus()
            await MainActor.run { notificationAuth = status }
            // 首次开启只建立基线，不补发历史完成通知
            await CompletionChecker.checkAndNotify()
            OrbixBackgroundTasks.scheduleRefresh()
        }
    }

    private func checkCompletionsNow() {
        isCheckingCompletions = true
        Task {
            await CompletionChecker.checkAndNotify()
            await MainActor.run { isCheckingCompletions = false }
        }
    }

    private func loadInfo() {
        notificationsEnabled = CompletionNotificationStore.isEnabled
        Task {
            let status = await CompletionChecker.authorizationStatus()
            await MainActor.run { notificationAuth = status }
        }
        appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let radarr = RadarrConfig.load()
        radarrStatus = radarr.isConfigured ? .checking : .notConfigured
        Task {
            if radarr.isConfigured {
                let ok = (try? await RadarrApi.shared.systemStatus(config: radarr)) != nil
                await MainActor.run { radarrStatus = ok ? .connected : .failed }
            }
        }
        let sonarr = ArrInstanceConfig.load(.sonarr)
        sonarrStatus = sonarr.isConfigured ? .checking : .notConfigured
        Task {
            if sonarr.isConfigured {
                let ok = (try? await SonarrApi.shared.systemStatus(config: sonarr)) != nil
                await MainActor.run { sonarrStatus = ok ? .connected : .failed }
            }
        }
        let prowlarr = ArrInstanceConfig.load(.prowlarr)
        prowlarrStatus = prowlarr.isConfigured ? .checking : .notConfigured
        Task {
            if prowlarr.isConfigured {
                let ok = (try? await ProwlarrApi.shared.systemStatus(config: prowlarr)) != nil
                await MainActor.run { prowlarrStatus = ok ? .connected : .failed }
            }
        }

        // 本地配置先展示，网络请求（qBit 版本、连接测试）后台补齐，页面不转圈
        Task {
            let config = await QBitApi.shared.loadSavedConfig()
            await MainActor.run {
                serverName = config?.name ?? "-"
                serverURL = config?.url ?? "-"
                username = config?.username ?? "-"
                serverHttps = config?.https ?? false
            }

            async let qbitVersion = try? QBitApi.shared.getAppVersion()
            async let testResult: CredentialsManager.TestResult? = {
                guard let cfg = config else { return nil }
                return await CredentialsManager.testConnection(
                    kind: .qBittorrent, host: cfg.host, port: cfg.port, https: cfg.https,
                    username: cfg.username, password: cfg.password,
                    path: cfg.path, backupURL: cfg.backupURL
                )
            }()

            let (version, sR) = await (qbitVersion, testResult)
            await MainActor.run {
                serverVersion = version ?? ""
                serverOnline = sR?.isSuccess
            }
        }
    }

    private func logout() {
        Task {
            await QBitApi.shared.clearActiveServer()
            onLogout()
        }
    }

    private func checkUpdate() {
        isCheckingUpdate = true
        Task {
            let check = await UpdateService.shared.check(force: true)
            await MainActor.run {
                updateCheck = check
                isCheckingUpdate = false
            }
        }
    }

    private func downloadUpdate(_ release: AppRelease) {
        isDownloading = true
        downloadProgress = 0
        Task {
            do {
                let url = try await UpdateService.shared.downloadIpa(release) { progress in
                    Task { @MainActor in downloadProgress = progress }
                }
                await MainActor.run {
                    isDownloading = false
                    shareIpa(url)
                }
            } catch {
                await MainActor.run {
                    isDownloading = false
                    downloadError = FriendlyError.message(for: error)
                }
            }
        }
    }

    private func shareIpa(_ url: URL) {
        guard let win = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let w = win.windows.first, let root = w.rootViewController else { return }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // iPad presents as a popover and crashes without an anchor.
        if let popover = activity.popoverPresentationController {
            popover.sourceView = root.view
            popover.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY,
                                        width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        root.present(activity, animated: true)
    }
}

#if DEBUG
#Preview {
    SettingsView(onLogout: {})
}
#endif
