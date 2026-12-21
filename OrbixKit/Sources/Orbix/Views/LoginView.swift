import SwiftUI
import UIKit

/// qBittorrent 添加/编辑服务器（主流式）：实例状态卡 + 完整地址 + 账号，
/// 保存时先验证连接，成功才落盘。与 Radarr 设置同一套设计。
struct LoginView: View {
    @Environment(\.dismiss) private var dismiss

    let server: ServerConfig?
    let onSave: (ServerConfig) -> Void

    @State private var name: String = ""
    @State private var url: String = ""
    @State private var backupURL: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var showPassword: Bool = false
    @State private var showAdvanced: Bool = false

    @State private var isConnecting = false
    @State private var status: Status = .unknown

    private enum Status: Equatable {
        case unknown
        case checking
        case connected
        case failed(message: String)
    }

    init(server: ServerConfig? = nil, onSave: @escaping (ServerConfig) -> Void) {
        self.server = server
        self.onSave = onSave
        _name = State(initialValue: server?.name ?? "")
        _url = State(initialValue: server?.url ?? "")
        _backupURL = State(initialValue: server?.backupURL ?? "")
        _username = State(initialValue: server?.username ?? "admin")
        _password = State(initialValue: server?.password ?? "")
    }

    private var normalizedURL: String? {
        RadarrConfig.normalizedURL(url, defaultPort: 8080)
    }

    private var normalizedBackupURL: String? {
        backupURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : RadarrConfig.normalizedURL(backupURL, defaultPort: 8080)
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
        if url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append(String(localized: "服务器地址", bundle: .module, comment: "Server address field"))
        } else if normalizedURL == nil {
            blockers.append(String(localized: "地址无效", bundle: .module, comment: "Invalid address"))
        }
        if normalizedBackupURL == nil {
            blockers.append(String(localized: "备用地址无效", bundle: .module, comment: "Invalid backup address"))
        }
        if username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append(String(localized: "用户名", bundle: .module, comment: "Username field"))
        }
        if password.isEmpty {
            blockers.append(String(localized: "密码", bundle: .module, comment: "Password field"))
        }
        return blockers
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    instanceCard

                    sectionHeader(String(localized: "连接", bundle: .module, comment: "Connection"))
                    card {
                        labeledRow(String(localized: "名称", bundle: .module, comment: "Name")) {
                            TextField(String(localized: "可选", bundle: .module, comment: "Optional"), text: $name)
                                .multilineTextAlignment(.trailing)
                                .autocorrectionDisabled()
                        }
                        divider
                        labeledRow(String(localized: "地址", bundle: .module, comment: "Address")) {
                            TextField("http://192.168.1.10:8080", text: $url)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        divider
                        labeledRow(String(localized: "备用地址", bundle: .module, comment: "Backup address")) {
                            TextField(String(localized: "可选，如外网域名", bundle: .module, comment: "Optional backup address"),
                                      text: $backupURL)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                    footer(String(localized: "直接粘贴 qBittorrent Web UI 的完整地址即可，支持反向代理路径；只填 IP 时自动补 http 和 8080 端口。填了备用地址后，主地址连不上时会自动切换（内网/外网各填一个）。", bundle: .module,
                                  comment: "qBittorrent URL hint"))
                    if usesInsecureHTTP {
                        Label(String(localized: "当前使用 HTTP 明文连接，账号密码会以明文传输；仅建议在可信的局域网内使用，外网请用 HTTPS。", bundle: .module,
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
                        labeledRow(String(localized: "用户名", bundle: .module, comment: "Username")) {
                            TextField("admin", text: $username)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        divider
                        labeledRow(String(localized: "密码", bundle: .module, comment: "Password")) {
                            Group {
                                if showPassword {
                                    TextField(String(localized: "Web UI 密码", bundle: .module, comment: "Web UI password"),
                                              text: $password)
                                } else {
                                    SecureField(String(localized: "Web UI 密码", bundle: .module, comment: "Web UI password"),
                                                text: $password)
                                }
                            }
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                            Button {
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityLabel(showPassword
                                ? String(localized: "隐藏密码", bundle: .module, comment: "Hide password")
                                : String(localized: "显示密码", bundle: .module, comment: "Show password"))

                            Button(String(localized: "粘贴", bundle: .module, comment: "Paste")) {
                                if let pasted = UIPasteboard.general.string {
                                    password = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                        }
                    }

                    sectionHeader(String(localized: "高级", bundle: .module, comment: "Advanced"))
                    card {
                        DisclosureGroup(isExpanded: $showAdvanced) {
                            VStack(alignment: .leading, spacing: 8) {
                                if let normalizedURL {
                                    Label(normalizedURL, systemImage: "link")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                } else {
                                    Text(String(localized: "填写地址后，这里会显示实际连接的完整 URL。", bundle: .module,
                                                comment: "URL preview placeholder"))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Text(OrbixStrings.infoSSLHint)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                        } label: {
                            Text(String(localized: "连接详情", bundle: .module, comment: "Connection details"))
                                .foregroundStyle(.primary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }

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
                            if isConnecting {
                                ProgressView()
                                    .tint(.white)
                            }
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
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(server != nil ? OrbixStrings.navEditServer : OrbixStrings.navAddServer)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(OrbixStrings.btnCancel) { dismiss() }
                        .disabled(isConnecting)
                }
            }
        }
    }

    // MARK: - Pieces

    private var instanceCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: [.blue, .cyan],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 2) {
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "qBittorrent" : name)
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
        case .unknown:
            return server == nil
                ? String(localized: "未配置", bundle: .module, comment: "Not configured")
                : String(localized: "未验证", bundle: .module, comment: "Unverified")
        }
    }

    private var statusDetail: String {
        switch status {
        case .connected:
            return String(localized: "刚刚连接", bundle: .module, comment: "Just connected")
        case .checking:
            return String(localized: "正在核对连接…", bundle: .module, comment: "Checking connection")
        case .failed:
            return String(localized: "检查地址和账号密码", bundle: .module, comment: "Check address and credentials")
        case .unknown:
            return normalizedURL ?? OrbixStrings.infoConfigHint
        }
    }

    private var statusColor: Color {
        switch status {
        case .connected: return .green
        case .checking: return .orange
        case .failed: return .red
        case .unknown: return .secondary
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
        VStack(spacing: 0) {
            content()
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16))
    }

    private var divider: some View {
        Divider()
            .padding(.leading, 16)
    }

    private func labeledRow<Content: View>(_ label: String,
                                           @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .frame(width: 72, alignment: .leading)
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

    private func buildConfig() -> ServerConfig? {
        guard let normalizedURL, let normalizedBackupURL,
              let components = URLComponents(string: normalizedURL),
              let host = components.host else { return nil }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return ServerConfig(
            name: trimmedName.isEmpty ? host : trimmedName,
            host: host,
            port: components.port ?? (components.scheme == "https" ? 443 : 80),
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            https: components.scheme == "https",
            path: components.path,
            backupURL: normalizedBackupURL
        )
    }

    private func saveAndConnect() {
        guard let config = buildConfig() else { return }
        isConnecting = true
        status = .checking
        AppHaptics.light()

        Task {
            let result = await QBitApi.testConnection(server: config)
            guard result.isSuccess else {
                await MainActor.run {
                    isConnecting = false
                    status = .failed(message: result.message)
                    AppHaptics.error()
                }
                return
            }

            let previous = await QBitApi.shared.loadSavedConfig()
            // 只有稳定身份（host/port/path/username）变了才删旧条目；
            // 只改密码/https/名称时 upsert 原地更新，不走删除（避免误清当前连接）
            if let server, !server.hasSameIdentity(as: config) {
                await QBitApi.shared.removeServer(server)
            }
            await QBitApi.shared.upsertServer(config)
            let wasActive = previous.map { prev in
                server.map { prev.hasSameIdentity(as: $0) } ?? prev.hasSameIdentity(as: config)
            } ?? true
            if wasActive {
                await QBitApi.shared.setActiveServer(config)
            }

            await MainActor.run {
                isConnecting = false
                status = .connected
                AppHaptics.success()
                onSave(config)
                dismiss()
            }
        }
    }
}

#if DEBUG
#Preview {
    LoginView { _ in }
}
#endif
