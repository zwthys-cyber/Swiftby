import SwiftUI

/// Radarr 下载队列与最近历史。
struct RadarrQueueHistoryView: View {
    @State private var segment: Segment = .queue
    @State private var queue: [RadarrQueueRecord] = []
    @State private var history: [RadarrHistoryRecord] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isConfigured = RadarrConfig.load().isConfigured

    private enum Segment: String, CaseIterable {
        case queue, history
        var title: String {
            switch self {
            case .queue: return String(localized: "队列", bundle: .module, comment: "Queue")
            case .history: return String(localized: "历史", bundle: .module, comment: "History")
            }
        }
    }

    var body: some View {
        Group {
            if !isConfigured {
                ContentUnavailableView {
                    Label(String(localized: "未配置 Radarr", bundle: .module, comment: "Radarr not configured"),
                          systemImage: "film.stack")
                } description: {
                    Text(String(localized: "请先在设置中连接 Radarr。", bundle: .module, comment: "Configure Radarr first"))
                } actions: {
                    NavigationLink(String(localized: "配置 Radarr", bundle: .module, comment: "Configure Radarr")) {
                        RadarrSettingsView()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    Section {
                        Picker(String(localized: "队列与历史", bundle: .module, comment: "Queue and history"), selection: $segment) {
                            ForEach(Segment.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    if let errorMessage {
                        Section {
                            HStack(spacing: 8) {
                                Label(errorMessage, systemImage: "exclamationmark.triangle")
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                Spacer(minLength: 0)
                                Button(OrbixStrings.btnRetry) { Task { await load() } }
                                    .font(.footnote.weight(.semibold))
                            }
                        }
                    }

                    switch segment {
                    case .queue: queueSection
                    case .history: historySection
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable { await load() }
            }
        }
        .navigationTitle(String(localized: "Radarr 队列与历史", bundle: .module, comment: "Radarr queue and history"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .task(id: segment) {
            // 队列页停留时每 10 秒自动刷新进度
            guard segment == .queue else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled, segment == .queue else { return }
                await load(showSpinner: false)
            }
        }
    }

    @ViewBuilder
    private var queueSection: some View {
        if queue.isEmpty {
            Section {
                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(String(localized: "正在加载队列…", bundle: .module, comment: "Loading queue"))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ContentUnavailableView {
                        Label(String(localized: "队列为空", bundle: .module, comment: "Queue is empty"),
                              systemImage: "tray")
                    } description: {
                        Text(String(localized: "Radarr 当前没有正在下载或等待导入的电影。", bundle: .module,
                                    comment: "Queue empty hint"))
                    } actions: {
                        Button(String(localized: "去发现", bundle: .module, comment: "Go discover")) {
                            NotificationCenter.default.post(name: Notification.Name("orbix.switchSegment"), object: 2)
                        }
                        .buttonStyle(.borderedProminent)
                        Button(OrbixStrings.btnRetry) { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                    .listRowBackground(Color.clear)
                }
            }
        } else {
            Section(String(format: String(localized: "%d 个任务", bundle: .module, comment: "N tasks"), queue.count)) {
                ForEach(queue) { record in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(record.displayTitle)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(2)
                        if let title = record.title, title != record.displayTitle {
                            Text(title)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        ProgressView(value: record.progress)
                        HStack(spacing: 10) {
                            Text("\(Int(record.progress * 100))%")
                                .monospacedDigit()
                            Text(record.statusLabel)
                                .foregroundStyle(record.errorMessage?.isEmpty == false ? Color.red : Color.secondary)
                                .lineLimit(1)
                            Spacer()
                            if let size = record.size, size > 0 {
                                Text(formatBytes(size))
                            }
                            if let timeleft = record.timeleft, !timeleft.isEmpty {
                                Label(Self.formatTimeLeft(timeleft), systemImage: "clock")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        if history.isEmpty {
            Section {
                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(String(localized: "正在加载历史…", bundle: .module, comment: "Loading history"))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ContentUnavailableView {
                        Label(String(localized: "暂无历史", bundle: .module, comment: "No history"),
                              systemImage: "clock.arrow.circlepath")
                    } actions: {
                        Button(String(localized: "刷新", bundle: .module, comment: "Refresh")) { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                    .listRowBackground(Color.clear)
                }
            }
        } else {
            Section {
                ForEach(history) { record in
                    HStack(spacing: 12) {
                        Image(systemName: Self.eventIcon(record.eventType))
                            .foregroundStyle(Self.eventColor(record.eventType))
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.displayTitle)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                Text(record.eventLabel)
                                if let date = record.dateValue {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            if let source = record.sourceTitle, source != record.displayTitle {
                                Text(source)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func load(showSpinner: Bool = true) async {
        isConfigured = RadarrConfig.load().isConfigured
        guard isConfigured else { return }
        if showSpinner { isLoading = true }
        do {
            async let queuePage = RadarrApi.shared.queue()
            async let historyPage = RadarrApi.shared.history()
            let (q, h) = try await (queuePage, historyPage)
            queue = q.records
            history = h.records
            errorMessage = nil
        } catch {
            errorMessage = FriendlyError.message(for: error)
        }
        isLoading = false
    }

    /// Radarr timeleft 形如 "00:12:34" 或 "1.02:03:04"（天.时:分:秒）
    static func formatTimeLeft(_ raw: String) -> String {
        var text = raw
        var days = 0
        if let dot = text.firstIndex(of: ".") {
            days = Int(text[..<dot]) ?? 0
            text = String(text[text.index(after: dot)...])
        }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3 else { return raw }
        let (h, m, s) = (parts[0], parts[1], parts[2])
        if days > 0 { return String(format: String(localized: "约 %d 天 %d 小时", bundle: .module, comment: "Time left days"), days, h) }
        if h > 0 { return String(format: String(localized: "约 %d 小时 %d 分", bundle: .module, comment: "Time left hours"), h, m) }
        if m > 0 { return String(format: String(localized: "约 %d 分钟", bundle: .module, comment: "Time left minutes"), m) }
        return String(format: String(localized: "约 %d 秒", bundle: .module, comment: "Time left seconds"), s)
    }

    private static func eventIcon(_ eventType: String?) -> String {
        switch eventType {
        case "grabbed": return "arrow.down.circle"
        case "downloadFolderImported": return "checkmark.circle.fill"
        case "downloadFailed": return "xmark.circle.fill"
        case "movieFileDeleted": return "trash"
        default: return "clock"
        }
    }

    private static func eventColor(_ eventType: String?) -> Color {
        switch eventType {
        case "downloadFolderImported": return .green
        case "downloadFailed": return .red
        case "grabbed": return .blue
        default: return .secondary
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { RadarrQueueHistoryView() }
}
#endif
