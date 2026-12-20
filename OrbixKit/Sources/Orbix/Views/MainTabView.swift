import SwiftUI
import UIKit

enum SearchSource: String, CaseIterable {
    case radarr
    case ppv141

    var displayName: String {
        switch self {
        case .radarr: return "Radarr"
        case .ppv141: return "141PPV"
        }
    }

    var icon: String {
        switch self {
        case .radarr: return "movieclapper"
        case .ppv141: return "network"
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
            Picker(String(localized: "搜索来源", comment: "Search source"), selection: $searchMode.source) {
                ForEach(SearchSource.allCases, id: \.self) { source in
                    Label(source.displayName, systemImage: source.icon)
                        .tag(source)
                }
            }
        } label: {
            Image(systemName: searchMode.source.icon)
        }
        .accessibilityLabel(String(localized: "切换搜索来源", comment: "Switch search source"))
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
            Picker("下载管理", selection: $selectedTab) {
                Text("任务").tag(0)
                Text("统计").tag(1)
                Text("搜索").tag(2)
                Text("设置").tag(3)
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
                        if visitedSearchSources.contains(.ppv141) {
                            SearchView(isActive: selectedTab == 2 && searchMode.source == .ppv141)
                                .opacity(searchMode.source == .ppv141 ? 1 : 0)
                                .allowsHitTesting(searchMode.source == .ppv141)
                                .accessibilityHidden(searchMode.source != .ppv141)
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
