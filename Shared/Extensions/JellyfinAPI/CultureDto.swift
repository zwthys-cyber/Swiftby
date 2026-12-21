//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI
import SwiftUI

extension CultureDto: Displayable {

    /// Localized name that keeps regional/script variants distinct.
    ///
    /// The server returns one culture per variant (zh-Hans, zh-Hant, zh-CN,
    /// zh-TW, ...), all sharing the same two/three-letter ISO codes.
    /// Localizing only the language code collapsed every variant to the
    /// same label (e.g. five rows of "中文"). Localizing the full culture
    /// identifier yields distinct labels such as 简体中文 / 繁体中文 /
    /// 中文（台湾）, while the stored preference remains the ISO code.
    var localizedDisplayName: String {
        if let name, name.contains("-"),
           let localized = Locale.current.localizedString(forIdentifier: name) {
            return localized
        }

        if let twoLetterISOLanguageName,
           let localized = Locale.current.localizedString(forLanguageCode: twoLetterISOLanguageName) {
            return localized
        }

        if let threeLetterISOLanguageNames,
           let localized = threeLetterISOLanguageNames
            .compactMap({ Locale.current.localizedString(forLanguageCode: $0) })
            .first {
            return localized
        }

        return displayName ?? L10n.unknown
    }

    var displayText: Text {
        localizedDisplayName
    }
}

extension CultureDto: @retroactive Identifiable {

    public var id: Int {
        hashValue
    }
}
