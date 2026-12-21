// SPDX-License-Identifier: MPL-2.0
import FactoryKit
import JellyfinAPI
import Orbix
import SwiftUI

struct OrbixLibraryPanel: View {
    let discovery: Bool
    @Injected(\.currentUserSession) private var userSession
    @EnvironmentObject private var tabs: TabCoordinator

    var body: some View {
        OrbixPanel(discovery: discovery, library: LibraryBridge(lookup: lookup, lookupSeries: lookupSeries, open: open))
    }

    @MainActor private func open(_ id: String) {
        guard let home = tabs.tabs.first else { return }
        tabs.selectedTabID = home.item.id
        home.coordinator.push(.item(id: id))
    }

    // The SDK supports a provider-present filter, not a specific TMDB identifier.
    // Page through the release year first so translated titles still match.
    @MainActor private func lookup(_ tmdb: Int, _ year: Int, _ title: String) async throws -> String? {
        guard let userSession, tmdb > 0 else { return nil }

        // 缓存命中时只核对单个条目（仍在且 TMDB ID 一致），免去分页扫库；
        // 核对失败说明条目已被删/换，失效后走完整扫描。
        let scope = "\(userSession.server.id)|\(userSession.user.id)"
        var cache = LibraryMatchCacheStore.load()
        if let cachedID = cache.lookup(scope: scope, tmdbID: tmdb) {
            var verify = Paths.GetItemsParameters()
            verify.userID = userSession.user.id
            verify.fields = [.providerIDs]
            verify.ids = [cachedID]
            let response = try await userSession.client.send(Paths.getItems(parameters: verify))
            if let item = response.value.items?.first,
               LibraryBridge.matches(tmdbID: tmdb, providers: item.providerIDs) {
                return cachedID
            }
            cache.invalidate(scope: scope, tmdbID: tmdb)
            LibraryMatchCacheStore.save(cache)
        }
        for byYear in [true, false] {
            if byYear && year <= 0 { continue }
            if !byYear && title.isEmpty { continue }
            var query = Paths.GetItemsParameters()
            query.userID = userSession.user.id
            query.fields = [.providerIDs]
            query.includeItemTypes = [.movie]
            query.isRecursive = true
            query.isMissing = false
            query.isPlaceHolder = false
            query.hasTmdbID = true
            if byYear { query.years = [year - 1, year, year + 1] }
            else { query.searchTerm = title }
            query.limit = 100
            var offset = 0
            repeat {
                try Task.checkCancellation()
                query.startIndex = offset
                let response = try await userSession.client.send(Paths.getItems(parameters: query))
                let items = response.value.items ?? []
                if let found = items.first(where: { LibraryBridge.matches(tmdbID: tmdb, providers: $0.providerIDs) }) {
                    if let foundID = found.id {
                        var updated = LibraryMatchCacheStore.load()
                        updated.store(scope: scope, tmdbID: tmdb, jellyfinID: foundID)
                        LibraryMatchCacheStore.save(updated)
                    }
                    return found.id
                }
                offset += items.count
                if items.isEmpty || offset >= (response.value.totalRecordCount ?? offset) { break }
            } while true
        }
        return nil
    }
}


extension OrbixLibraryPanel {
    // 剧集匹配：按 TVDB ID 缓存（复用 LibraryMatchCache），命中核对单条目；
    // 未命中按剧名搜索 Jellyfin 剧集并核对 ProviderIds 的 tvdb/tmdb。
    @MainActor private func lookupSeries(_ tvdb: Int, _ tmdb: Int, _ year: Int, _ title: String) async throws -> String? {
        guard let userSession, tvdb > 0 || tmdb > 0 else { return nil }

        let scope = "\(userSession.server.id)|\(userSession.user.id)"
        var cache = LibraryMatchCacheStore.load()
        if tvdb > 0, let cachedID = cache.lookupSeries(scope: scope, tvdbID: tvdb) {
            var verify = Paths.GetItemsParameters()
            verify.userID = userSession.user.id
            verify.fields = [.providerIDs]
            verify.ids = [cachedID]
            let response = try await userSession.client.send(Paths.getItems(parameters: verify))
            if let item = response.value.items?.first,
               LibraryBridge.matchesSeries(tvdbID: tvdb, tmdbID: tmdb, providers: item.providerIDs) {
                return cachedID
            }
            cache.invalidateSeries(scope: scope, tvdbID: tvdb)
            LibraryMatchCacheStore.save(cache)
        }

        guard !title.isEmpty else { return nil }
        var query = Paths.GetItemsParameters()
        query.userID = userSession.user.id
        query.fields = [.providerIDs]
        query.includeItemTypes = [.series]
        query.isRecursive = true
        query.isMissing = false
        query.isPlaceHolder = false
        query.searchTerm = title
        query.limit = 50
        let response = try await userSession.client.send(Paths.getItems(parameters: query))
        let items = response.value.items ?? []
        if let found = items.first(where: {
            LibraryBridge.matchesSeries(tvdbID: tvdb, tmdbID: tmdb, providers: $0.providerIDs)
        }) {
            if let foundID = found.id, tvdb > 0 {
                var updated = LibraryMatchCacheStore.load()
                updated.storeSeries(scope: scope, tvdbID: tvdb, jellyfinID: foundID)
                LibraryMatchCacheStore.save(updated)
            }
            return found.id
        }
        return nil
    }
}
