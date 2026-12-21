import SwiftUI
import UIKit

/// Prowlarr / Sonarr 实例设置，与 Radarr v2 同一模式：
/// 实例状态卡 + 完整地址 + 备用地址 + API Key，保存时先验证连接，成功才落盘。
struct ArrInstanceSettingsView: View {
    let service: ArrService
    let systemImage: String
    let gradientColors: [Color]
    let urlPlaceholder: String
    let apiKeyHint: String
    let testConnection: (ArrInstanceConfig) async throws -> String

    @State private var config: ArrInstanceConfig
    @State private var savedConfig: ArrInstanceConfig
    @State private var status: Status = .unknown
    @State private var isConnecting = false
    @State private var showKey = false
    @State private var showDeleteConfirm = false
    @State private var showSavedToast = false
    @State private var didInitialCheck = false
    /// Invalidates in-flight check/save completions (e.g. after delete).
    @State private var operationToken = UUID()

    init(service: ArrService, systemImage: String, gradientColors: [Color],
         urlPlaceholder: String, apiKeyHint: String,
         testConnection: @escaping (ArrInstanceConfig) async throws -> String) {
        self.service = service
        self.systemImage = systemImage
        self.gradientColors = gradientColors
        self.urlPlaceholder = urlPlaceholder
        self.apiKeyHint = apiKeyHint
        self.testConnection = testConnection
        let loaded = ArrInstanceConfig.load(service)
        _config = State(initialValue: loaded)
        _savedConfig = State(initialValue: loaded)
    }

    private enum Status: Equatable {
        case unknown, checking, connected(version: String), failed(message: String), notConfigured
    }

    private var normalizedURL: String? {
        RadarrConfig.normalizedURL(config.url, defaultPort: service.defaultPort)
    }

    private var normalizedBackupURL: String? {
        config.backupURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : RadarrConfig.normalizedURL(config.backupURL, defaultPort: service.defaultPort)
    }

    private var usesInsecureHTTP: Bool {
        AddressFallback.isInsecureHTTP(normalizedURL)
            || AddressFallback.isInsecureHTTP(normalizedBackupURL)
    }

    private var canConnect: Bool {
        !isConnecting && connectBlockers.isEmpty
    }

    /// 「保存并连接」不可用时还差什么，显示在按钮下方
    private var connectBlockers: [String] {
        var blockers: [String] = []
        if config.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append(String(localized: "服务器地址", bundle: .module, comment: "Server address field"))
        } else if normalizedURL == nil {
            blockers.append(String(localized: "地址无效", bundle: .module, comment: "Invalid address"))
        }
        if normalizedBackupURL == nil {
            blockers.append(String(localized: "备用地址无效", bundle: .module, comment: "Invalid backup address"))
        }
        if config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("API Key")
        }
        return blockers
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                instanceCard

                sectionHeader(String(localized: "连接", bundle: .module, comment: "Connection"))
                card {
                    labeledRow(String(localized: "名称", bundle: .module, comment: "Name")) {
                        TextField(service.displayName, text: $config.name)
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                    }
                    divider
                    labeledRow(String(localized: "地址", bundle: .module, comment: "Address")) {
                        TextField(urlPlaceholder, text: $config.url)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    divider
                    labeledRow(String(localized: "备用地址", bundle: .module, comment: "Backup address")) {
                        TextField(String(localized: "可选，如外网域名", bundle: .module, comment: "Optional backup address"),
                                  text: $config.backupURL)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                footer(String(format: String(localized: "直接粘贴完整地址即可，支持反向代理路径；只填 IP 时自动补 http 和 %d 端口。填了备用地址后，主地址连不上时会自动切换（内网/外网各填一个）。", bundle: .module,
                                             comment: "Arr URL hint"), service.defaultPort))
                if usesInsecureHTTP {
                    Label(String(localized: "当前使用 HTTP 明文连接，API Key 会以明文传输；仅建议在可信的局域网内使用，外网请用 HTTPS。", bundle: .module,
                                 comment: "Insecure HTTP warning"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.top, 7)
                        .padding(.leading, 4)
                }
                if normalizedBackupURL == nil {
                    Label(String(localized: "备用地址格式不正确，请粘贴完整 URL 或留空。", bundle: .module,
                                 comment: "Invalid backup address"),
                          systemImage: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.top, 7)
                        .padding(.leading, 4)
                }

                sectionHeader(String(localized: "认证", bundle: .module, comment: "Authentication"))
                card {
                    labeledRow("API Key") {
                        Group {
                            if showKey {
                                TextField(String(localized: "粘贴 API Key", bundle: .module, comment: "Paste API key"),
                                          text: $config.apiKey)
                            } else {
                                SecureField(String(localized: "粘贴 API Key", bundle: .module, comment: "Paste API key"),
                                            text: $config.apiKey)
                            }
                        }
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel(showKey
                            ? String(localized: "隐藏 API Key", bundle: .module, comment: "Hide API key")
                            : String(localized: "显示 API Key", bundle: .module, comment: "Show API key"))

                        Button(String(localized: "粘贴", bundle: .module, comment: "Paste")) {
                            if let pasted = UIPasteboard.general.string {
                                config.apiKey = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                    }
                }
                footer(apiKeyHint)

                if case .failed(let message) = status {
                    Label(message, systemImage: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .padding(.top, 16)
                }

                Button {
                    saveAndConnect()
                } label: {
                    HStack(spacing: 8) {
                        if isConnecting { ProgressView().tint(.white) }
                        Text(isConnecting
                             ? String(localized: "正在验证连接…", bundle: .module, comment: "Verifying connection")
                             : String(localized: "保存并连接", bundle: .module, comment: "Save and connect"))
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .disabled(!canConnect)
                .padding(.top, 24)
                if !connectBlockers.isEmpty {
                    Label(String(format: String(localized: "还差：%@", bundle: .module, comment: "Still missing fields"),
                                 connectBlockers.joined(separator: "、")),
                          systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                }

                if savedConfig.isConfigured {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Text(String(localized: "删除这个实例", bundle: .module, comment: "Delete instance"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 16))
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(service.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toast(isPresented: $showSavedToast, type: .success,
               message: String(localized: "已保存并连接", bundle: .module, comment: "Saved and connected"))
        .confirmationDialog(String(format: String(localized: "删除这个 %@ 实例？", bundle: .module, comment: "Delete Arr instance"),
                                   service.displayName),
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button(String(localized: "删除", bundle: .module, comment: "Delete"), role: .destructive) {
                deleteInstance()
            }
            Button(OrbixStrings.btnCancel, role: .cancel) {}
        } message: {
            Text(String(format: String(localized: "只会清除本机保存的地址和 API Key，不会影响 %@ 服务器。", bundle: .module,
                                       comment: "Delete instance message"), service.displayName))
        }
        .onAppear {
            guard !didInitialCheck else { return }
            didInitialCheck = true
            if savedConfig.isConfigured {
                checkSavedConnection()
            } else {
                status = .notConfigured
            }
        }
    }

    // MARK: - Pieces

    private var instanceCard: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: gradientColors,
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 2) {
                Text(config.displayName)
                    .font(.headline)
                    .lineLimit(1)
                Text(statusDetail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
                Text(statusLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(statusColor)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18))
    }

    private var statusLabel: String {
        switch status {
        case .connected: return String(localized: "已连接", bundle: .module, comment: "Connected")
        case .checking: return String(localized: "连接中", bundle: .module, comment: "Connecting")
        case .failed: return String(localized: "未连接", bundle: .module, comment: "Not connected")
        case .notConfigured: return String(localized: "未配置", bundle: .module, comment: "Not configured")
        case .unknown: return String(localized: "未验证", bundle: .module, comment: "Unverified")
        }
    }

    private var statusDetail: String {
        switch status {
        case .connected(let version):
            return String(format: String(localized: "%@ v%@ · 刚刚连接", bundle: .module, comment: "Connected version"),
                          service.displayName, version)
        case .checking:
            return String(localized: "正在核对连接…", bundle: .module, comment: "Checking connection")
        case .failed:
            return savedConfig.baseURL.isEmpty
                ? String(localized: "检查地址和 API Key", bundle: .module, comment: "Check address and key")
                : savedConfig.baseURL
        case .notConfigured:
            return String(localized: "填写地址和 API Key 后连接", bundle: .module, comment: "Fill in to connect")
        case .unknown:
            return savedConfig.baseURL.isEmpty ? service.displayName : savedConfig.baseURL
        }
    }

    private var statusColor: Color {
        switch status {
        case .connected: return .green
        case .checking: return .orange
        case .failed: return .red
        case .notConfigured, .unknown: return .secondary
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 22)
            .padding(.bottom, 7)
            .padding(.leading, 4)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16))
    }

    private var divider: some View {
        Divider().padding(.leading, 16)
    }

    private func labeledRow<Content: View>(_ label: String,
                                           @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label).frame(width: 72, alignment: .leading)
            content()
        }
        .frame(minHeight: 54)
        .padding(.horizontal, 16)
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.top, 7)
            .padding(.leading, 4)
    }

    // MARK: - Actions

    private func checkSavedConnection() {
        let token = UUID()
        operationToken = token
        status = .checking
        let target = savedConfig
        Task {
            do {
                let version = try await testConnection(target)
                await MainActor.run {
                    guard operationToken == token else { return }
                    status = .connected(version: version)
                }
            } catch {
                await MainActor.run {
                    guard operationToken == token else { return }
                    status = .failed(message: Self.describe(error))
                }
            }
        }
    }

    private func saveAndConnect() {
        guard let normalizedURL, let normalizedBackupURL else { return }
        var draft = config
        draft.url = normalizedURL
        draft.backupURL = normalizedBackupURL
        draft.apiKey = draft.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft.name = service.displayName
        }

        let token = UUID()
        operationToken = token
        isConnecting = true
        status = .checking
        AppHaptics.light()
        Task {
            do {
                let version = try await testConnection(draft)
                await MainActor.run {
                    // Deleted (or superseded) while connecting: do not
                    // resurrect the instance by saving the draft.
                    guard operationToken == token else { return }
                    draft.save()
                    config = draft
                    savedConfig = draft
                    isConnecting = false
                    status = .connected(version: version)
                    AppHaptics.success()
                    showSavedToast = true
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        showSavedToast = false
                    }
                }
            } catch {
                await MainActor.run {
                    guard operationToken == token else { return }
                    isConnecting = false
                    status = .failed(message: Self.describe(error))
                    AppHaptics.error()
                }
            }
        }
    }

    private func deleteInstance() {
        operationToken = UUID()
        isConnecting = false
        ArrInstanceConfig.clearSaved(service)
        config = ArrInstanceConfig(service: service)
        savedConfig = ArrInstanceConfig(service: service)
        status = .notConfigured
        AppHaptics.success()
    }

    private static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet:
                return String(localized: "连不上服务器，请检查地址、端口和网络。", bundle: .module, comment: "Cannot reach server")
            case .secureConnectionFailed, .serverCertificateUntrusted,
                 .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid:
                return String(localized: "HTTPS 证书有问题，请检查证书或改用 http 地址。", bundle: .module, comment: "TLS certificate problem")
            case .badURL, .unsupportedURL:
                return String(localized: "地址格式不正确，请粘贴完整 URL。", bundle: .module, comment: "Bad URL")
            default:
                break
            }
        }
        return FriendlyError.message(for: error)
    }
}

struct ProwlarrSettingsView: View {
    var body: some View {
        ArrInstanceSettingsView(
            service: .prowlarr,
            systemImage: "magnifyingglass.circle.fill",
            gradientColors: [.purple, .indigo],
            urlPlaceholder: "http://192.168.1.10:9696",
            apiKeyHint: String(localized: "在 Prowlarr 网页端「设置 → 通用 → 安全」中查看；搜索会复用 Prowlarr 里已配置的全部索引器。", bundle: .module,
                               comment: "Where to find Prowlarr API key")
        ) { config in
            try await ProwlarrApi.shared.systemStatus(config: config)
        }
    }
}
