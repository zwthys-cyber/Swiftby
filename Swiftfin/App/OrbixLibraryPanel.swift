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
        OrbixPanel(discovery: discovery, library: LibraryBridge(lookup: lookup, open: open))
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
                    return found.id
                }
                offset += items.count
                if items.isEmpty || offset >= (response.value.totalRecordCount ?? offset) { break }
            } while true
        }
        return nil
    }
}
