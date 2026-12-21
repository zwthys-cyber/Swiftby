//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Orbix
import SwiftUI
import UIKit

@main
struct SwiftfinApp: App {

    init() {
        // 下载完成通知的后台刷新任务必须在启动完成前注册
        OrbixBackgroundTasks.register()
        Self.configure()

        UIScrollView.appearance().keyboardDismissMode = .onDrag

        // Sometimes the tab bar won't appear properly on push, always have material background.
        UITabBar.appearance().scrollEdgeAppearance = UITabBarAppearance(idiom: .unspecified)

        Task {
            await SwiftfinSpotlight.addSwiftfinToSpotlight()
        }
    }

    var body: some Scene {
        WindowGroup {
            OrbixAccess { RootView() }
        }
    }
}

extension UINavigationController {

    /// Remove back button text
    override open func viewWillLayoutSubviews() {
        navigationBar.topItem?.backButtonDisplayMode = .minimal
    }
}
