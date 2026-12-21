//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension VideoPlayer.PlaybackControls.Toolbar.ActionButtons {

    /// 画面比例：轻点依次循环六种模式，长按直接选模式
    struct AspectFill: View {

        @Environment(ViewState.self)
        private var viewState

        @ContentBuilder
        var body: some View {
            Menu {

                Picker("画面比例", selection: Binding(
                    get: { viewState.aspectMode },
                    set: { viewState.setAspectMode($0) }
                )) {
                    ForEach(ViewState.AspectMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } label: {
                Label {
                    Text(L10n.aspectFill)
                } icon: {
                    Image(systemName: viewState.isVideoEnlarged ?
                        VideoPlayerActionButton.aspectFill.secondarySystemImage :
                        VideoPlayerActionButton.aspectFill.systemImage)
                }
            } primaryAction: {
                viewState.cycleAspectMode()
            }
        }
    }
}
