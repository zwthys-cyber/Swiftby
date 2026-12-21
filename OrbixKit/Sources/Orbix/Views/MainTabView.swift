import SwiftUI
import UIKit

enum SearchSource: String, CaseIterable {
    case radarr
    case prowlarr

    var displayName: String {
        switch self {
        case .radarr: return "Radarr"
        case .prowlarr: return "Prowlarr"
        }
    }

    var icon: String {
        switch self {
        case .radarr: return "movieclapper"
        case .prowlarr: return "magnifyingglass"
        }
    }
}

final class SearchModeState: ObservableObject {
    @Published var source: SearchSource = .radarr
    static let shared = SearchModeState()
}

/// 搜索来源切换菜单（三个搜索页共用）
struct SearchSourceMenu: View {
    @ObservedObject private var searchMode = SearchModeState.shared

    var body: some View {
        Menu {
            Picker(String(localized: "搜索来源", bundle: .module, comment: "Search source"), selection: $searchMode.source) {
                ForEach(SearchSource.allCases, id: \.self) { source in
                    Label(source.displayName, systemImage: source.icon)
                        .tag(source)
                }
            }
        } label: {
            Image(systemName: searchMode.source.icon)
        }
        .accessibilityLabel(String(localized: "切换搜索来源", bundle: .module, comment: "Switch search source"))
    }
}

struct MainTabView: View {
    let initialTab: Int?
    let onLogout: () -> Void

    @State private var selectedTab = 0
    /// 已访问过的分段保持存活，切回来不丢滚动位置/搜索词/轮询状态；
    /// 未访问的分段不提前创建，避免启动时就触发搜索页加载。
    @State private var visitedTabs: Set<Int> = [0]
    @State private var visitedSearchSources: Set<SearchSource> = [.radarr]
    @ObservedObject private var searchMode = SearchModeState.shared

    var body: some View {
        VStack(spacing: 0) {
            Picker(String(localized: "下载管理", bundle: .module, comment: "Downloads"), selection: $selectedTab) {
                Text(String(localized: "任务", bundle: .module, comment: "Tasks")).tag(0)
                Text(String(localized: "统计", bundle: .module, comment: "Stats")).tag(1)
                Text(String(localized: "搜索", bundle: .module, comment: "Search")).tag(2)
                Text(String(localized: "设置", bundle: .module, comment: "Settings")).tag(3)
            }.pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 6)
            ZStack {
                segment(0) { TorrentListView(isActive: selectedTab == 0) }
                segment(1) { StatsView(isActive: selectedTab == 1) }
                segment(2) {
                    ZStack {
                        if visitedSearchSources.contains(.radarr) {
                            RadarrSearchView(isActive: selectedTab == 2 && searchMode.source == .radarr)
                                .opacity(searchMode.source == .radarr ? 1 : 0)
                                .allowsHitTesting(searchMode.source == .radarr)
                                .accessibilityHidden(searchMode.source != .radarr)
                        }
                        if visitedSearchSources.contains(.prowlarr) {
                            SearchView(isActive: selectedTab == 2 && searchMode.source == .prowlarr)
                                .opacity(searchMode.source == .prowlarr ? 1 : 0)
                                .allowsHitTesting(searchMode.source == .prowlarr)
                                .accessibilityHidden(searchMode.source != .prowlarr)
                        }
                    }
                }
                segment(3) { SettingsView(onLogout: onLogout, isActive: selectedTab == 3) }
            }
        }
        .tint(.blue)
        .onAppear {
            if let tab = initialTab {
                selectedTab = tab
                visitedTabs.insert(tab)
            }
        }
        .onChange(of: selectedTab) { _, tab in
            visitedTabs.insert(tab)
            AppHaptics.light()
        }
        .onChange(of: searchMode.source) { _, source in
            visitedSearchSources.insert(source)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("orbix.switchSegment"))) { notification in
            if let tab = notification.object as? Int, (0...3).contains(tab) {
                selectedTab = tab
            }
        }
    }

    @ViewBuilder
    private func segment<Content: View>(_ tab: Int, @ViewBuilder content: () -> Content) -> some View {
        if visitedTabs.contains(tab) {
            content()
                .opacity(selectedTab == tab ? 1 : 0)
                .allowsHitTesting(selectedTab == tab)
                .accessibilityHidden(selectedTab != tab)
                .zIndex(selectedTab == tab ? 1 : 0)
        }
    }
}

#if DEBUG
#Preview {
    MainTabView(initialTab: nil, onLogout: {})
}
#endif
