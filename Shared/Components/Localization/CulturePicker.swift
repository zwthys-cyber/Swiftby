//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI
import SwiftUI

// TODO: This only shows `None` when the device is offline or there is no server connection.
// - Need a local version purely off Apple's localization values
// TODO: Option to remove `None` as an option
// - Likely just an init for Binding<String> instead of Binding<String?>
struct CulturePicker: View {

    @State
    private var viewModel: PagingLibraryViewModel<CultureLibrary>

    private let isUsingTwoLetterISO: Bool
    private let selection: Binding<String?>
    private let title: Text

    init(_ title: some Displayable, twoLetterISOLanguageName: Binding<String?>) {
        self.isUsingTwoLetterISO = true
        self.selection = twoLetterISOLanguageName
        self.title = title.displayText
        self._viewModel = .init(initialValue: .init(library: .init()))
    }

    init(_ title: some Displayable, threeLetterISOLanguageName: Binding<String?>) {
        self.isUsingTwoLetterISO = false
        self.selection = threeLetterISOLanguageName
        self.title = title.displayText
        self._viewModel = .init(initialValue: .init(library: .init()))
    }

    /// Cultures with true duplicates removed: variants that share both the
    /// stored ISO code and the localized label are indistinguishable in the
    /// picker, so only the first is shown. Variants with distinct labels
    /// (简体中文 vs 繁体中文) are kept.
    private var cultures: [CultureDto] {
        var seen = Set<String>()
        return viewModel.elements.filter { culture in
            let code = isUsingTwoLetterISO
                ? culture.twoLetterISOLanguageName
                : culture.threeLetterISOLanguageName
            let key = "\(code ?? "")|\(culture.localizedDisplayName)"
            return seen.insert(key).inserted
        }
    }

    /// Resolves a stored ISO code back to a culture. Several variants share
    /// one code (all Chinese variants store as "chi"); prefer the Simplified
    /// Chinese variant so the picker highlights 简体中文 instead of whichever
    /// variant the server happened to list first.
    private func culture(forStoredCode code: String?) -> CultureDto? {
        guard let code else { return nil }

        let matches = cultures.filter {
            (isUsingTwoLetterISO ? $0.twoLetterISOLanguageName : $0.threeLetterISOLanguageName) == code
        }

        if code == "zh" || code == "chi" || code == "zho" {
            if let simplified = matches.first(where: { $0.name?.localizedCaseInsensitiveContains("hans") == true }) {
                return simplified
            }
            if let mainland = matches.first(where: { $0.name?.hasSuffix("-CN") == true }) {
                return mainland
            }
        }

        return matches.first
    }

    private var currentCulture: CultureDto? {
        culture(forStoredCode: selection.wrappedValue)
    }

    @ContentBuilder
    private var picker: some View {
        let _selection = selection.map(
            getter: { iso in culture(forStoredCode: iso) },
            setter: { culture in
                isUsingTwoLetterISO
                    ? culture?.twoLetterISOLanguageName
                    : culture?.threeLetterISOLanguageName
            }
        )

        Picker(
            title,
            sources: cultures,
            selection: _selection
        )
    }

    @ContentBuilder
    var body: some View {
        Group {
            #if os(tvOS)
            ListRowMenu(
                title,
                subtitle: currentCulture
            ) {
                picker
            }
            .menuStyle(.borderlessButton)
            .listRowInsets(.zero)
            #else
            picker
            #endif
        }
        .enabled(viewModel.state == .content)
        .onFirstAppear {
            viewModel.refresh()
        }
    }
}
