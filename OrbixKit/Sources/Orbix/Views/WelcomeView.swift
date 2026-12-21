import SwiftUI

struct WelcomeView: View {
    let onAddServer: () -> Void
    @State private var qbitConfigured = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                GlowingLogo(size: 88)

                Text("Orbix")
                    .font(.system(.title, design: .rounded).bold())

                Text(OrbixStrings.welcomeQBittorrent)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                serviceChecklist
                    .padding(.horizontal, 20)

                VStack(spacing: 12) {
                    FeatureTile(
                        icon: "plus.app.fill",
                        title: OrbixStrings.navAddServer,
                        subtitle: OrbixStrings.welcomeSubtitle1
                    )
                    FeatureTile(
                        icon: "link",
                        title: OrbixStrings.welcomeAddServer,
                        subtitle: OrbixStrings.welcomeSubtitle2
                    )
                    FeatureTile(
                        icon: "arrow.down.doc.fill",
                        title: OrbixStrings.welcomeManageTorrents,
                        subtitle: OrbixStrings.welcomeSubtitle3
                    )
                }
                .padding(.horizontal, 20)

                Spacer()

                Button {
                    AppHaptics.medium()
                    onAddServer()
                } label: {
                    Label(OrbixStrings.btnStartSetup, systemImage: "plus.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
        }
        .task {
            let servers = await QBitApi.shared.loadServers()
            qbitConfigured = !servers.isEmpty
        }
    }

    /// 四个服务的配置状态清单：qBittorrent 必需，其余可选、之后再配。
    private var serviceChecklist: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "需要连接的服务", bundle: .module, comment: "Services to connect"))
                .font(.subheadline.weight(.semibold))
            checklistRow(icon: "arrow.down.circle.fill", color: .blue, name: "qBittorrent",
                         requirement: String(localized: "必需 · 下载任务", bundle: .module, comment: "Required download client"),
                         configured: qbitConfigured)
            checklistRow(icon: "film.stack", color: .orange, name: "Radarr",
                         requirement: String(localized: "可选 · 电影发现与入库", bundle: .module, comment: "Optional movies"),
                         configured: RadarrConfig.load().isConfigured)
            checklistRow(icon: "tv", color: .blue, name: "Sonarr",
                         requirement: String(localized: "可选 · 剧集发现与入库", bundle: .module, comment: "Optional series"),
                         configured: ArrInstanceConfig.load(.sonarr).isConfigured)
            checklistRow(icon: "magnifyingglass.circle", color: .purple, name: "Prowlarr",
                         requirement: String(localized: "可选 · 索引器搜索", bundle: .module, comment: "Optional indexer search"),
                         configured: ArrInstanceConfig.load(.prowlarr).isConfigured)
            Text(String(localized: "先连接 qBittorrent 即可开始使用，其余服务之后在「下载 → 设置」里随时添加。", bundle: .module, comment: "Optional services hint"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func checklistRow(icon: String, color: Color, name: String, requirement: String, configured: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline.weight(.medium))
                Text(requirement).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Label(configured
                    ? String(localized: "已配置", bundle: .module, comment: "Configured")
                    : String(localized: "未配置", bundle: .module, comment: "Not configured"),
                  systemImage: configured ? "checkmark.circle.fill" : "circle")
                .font(.caption.weight(.medium))
                .foregroundStyle(configured ? Color.green : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    WelcomeView(onAddServer: {})
}
#endif

private struct FeatureTile: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.15))
                    .frame(width: 48, height: 48)

                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))

                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

