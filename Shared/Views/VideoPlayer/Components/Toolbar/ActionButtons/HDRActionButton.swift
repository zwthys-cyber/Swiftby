//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import SwiftUI

extension VideoPlayer.PlaybackControls.Toolbar.ActionButtons {

    /// HDR output mode submenu. The MPV player's HDR policy is fixed when
    /// the player is created, so this writes the same stored value as
    /// Settings and takes effect from the next playback.
    struct HDRMenu: View {

        @Default(.VideoPlayer.hdrMode)
        private var hdrMode

        @ContentBuilder
        var body: some View {
            Menu(
                "HDR · \(hdrMode.localizedName)",
                systemImage: VideoPlayerActionButton.hdr.systemImage
            ) {
                Picker("HDR", selection: $hdrMode) {
                    ForEach(HDRPlaybackMode.allCases, id: \.self) { mode in
                        mode.displayText
                            .tag(mode)
                    }
                }

                Divider()

                Text(L10n.hdrAppliesNextPlayback)
            }
        }
    }
}
