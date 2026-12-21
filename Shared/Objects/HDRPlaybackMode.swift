//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import MPVUI
import SwiftUI

/// User-facing HDR output preference for the MPV player.
///
/// `automatic` matches the source and display (HDR10/DV sources render in
/// HDR on EDR displays, SDR stays SDR). `always` requests HDR output
/// whenever the platform permits it. `off` tone-maps HDR sources to SDR.
enum HDRPlaybackMode: String, CaseIterable, Displayable, Storable {

    case automatic
    case always
    case off

    var displayText: Text {
        switch self {
        case .automatic:
            L10n.auto
        case .always:
            L10n.hdrRequestAlways
        case .off:
            L10n.hdrConvertSDR
        }
    }

    var localizedName: String {
        switch self {
        case .automatic:
            L10n.auto
        case .always:
            L10n.hdrRequestAlways
        case .off:
            L10n.hdrConvertSDR
        }
    }

    var mpvPolicy: MPVHDRPolicy {
        switch self {
        case .automatic:
            .automatic
        case .always:
            .always
        case .off:
            .disabled
        }
    }
}
