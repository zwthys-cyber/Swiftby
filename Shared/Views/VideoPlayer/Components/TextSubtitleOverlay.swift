//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import MediaAccessibilityKit
import MPVUI
import SwiftUI

struct TextSubtitleOverlay: View {

    @Environment(\.scenePhase)
    private var scenePhase

    let snapshot: TextSubtitleSnapshot
    let videoLayout: VideoPlayer.VideoLayout
    var controls: VideoPlayer.ViewState? = nil
    var dual = false
    var reportCaptions: (@MainActor ([String]) -> Void)? = TextSubtitleReporting.reportToSystem

    @ContentBuilder
    var body: some View {
        TextSubtitleOverlayContent(snapshot: snapshot, videoLayout: videoLayout, controls: controls, dual: dual)
            .modifier(
                TextSubtitleReporting(
                    snapshot: snapshot,
                    isVisible: scenePhase == .active,
                    reportCaptions: reportCaptions
                )
            )
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(snapshot.text)
            .accessibilityHidden(snapshot.isEmpty)
    }
}

private struct TextSubtitleOverlayContent: View {

    @AdaptiveLayout
    private var viewLayout

    @State
    private var captionStyle = Self.currentSystemStyle

    let snapshot: TextSubtitleSnapshot
    let videoLayout: VideoPlayer.VideoLayout

    let controls: VideoPlayer.ViewState?
    let dual: Bool

    private var basePointSize: CGFloat {
        viewLayout.value(standard: 21, large: 36)
    }

    private static var currentSystemStyle: CaptionStyle {
        if #available(iOS 26, tvOS 26, *), let profile = CaptionProfile.active {
            return profile.style
        }

        return .current
    }

    private func refreshCaptionStyle() {
        captionStyle = Self.currentSystemStyle
    }

    @ContentBuilder
    var body: some View {
        Group {
            #if os(iOS)
            if dual || controls == nil || controls?.isPresentingProgress == true ||
                snapshot.regions.contains(where: { $0.role == .secondary }) {
                adaptiveCaptions
            } else {
                authoredCaptions
            }
            #else
            authoredCaptions
            #endif
        }
        .task {
            for await _ in CaptionPreferences.updates { refreshCaptionStyle() }
        }
        .onNotification(.applicationDidBecomeActive, perform: refreshCaptionStyle)
    }

    #if os(iOS)
    private var adaptiveCaptions: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let secondary = snapshot.regions.filter { $0.role == .secondary }.map(\.text).joined(separator: "\n")
            let primary = snapshot.regions.filter { $0.role != .secondary }.map(\.text).joined(separator: "\n")
            let rect = captionBands(size: size, secondary: !secondary.isEmpty).frame
            let font = min(basePointSize, max(10, size.width / 20), max(10, size.height / 14))
            VStack(spacing: max(3, font * 0.2)) {
                if !secondary.isEmpty {
                    CaptionText(secondary, baseSize: font * 0.85, style: captionStyle)
                }
                if !primary.isEmpty {
                    CaptionText(primary, baseSize: font, style: captionStyle)
                }
            }
            .multilineTextAlignment(.center)
            .lineSpacing(font * 0.12)
            .frame(width: rect.width)
            .fixedSize(horizontal: false, vertical: true)
            .visualEffect { content, proxy in
                content.scaleEffect(
                    SubtitleBands.scale(content: proxy.size.height, available: rect.height),
                    anchor: .bottom
                )
            }
            .frame(width: rect.width, height: rect.height, alignment: .bottom)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
        }
    }

    private func captionBands(size: CGSize, secondary: Bool) -> SubtitleBands {
        let safe = controls?.systemInsets ?? EdgeInsets()
        let toolbar = controls?.visibleElements.contains(.toolbar) == true
        let progress = controls?.isPresentingProgress == true
        let buttons = controls?.visibleElements.contains(.playbackButtons) == true
        let offset = controls?.playbackButtonsInsets ?? EdgeInsets()
        let center = (size.height + offset.top - offset.bottom) / 2
        let margin = min(32, size.height * 0.075)
        let reserved = max(safe.bottom, controls?.supplementVisibleHeight ?? 0)
        let bottom = progress ? reserved + max(32, controls?.subtitleProgressHeight ?? 0) + 6 : max(safe.bottom, margin)
        return SubtitleBands(
            size: size, top: toolbar ? max(viewLayout.edgePadding, safe.top) + 54 : max(margin, safe.top),
            bottom: bottom, side: max(safe.leading, safe.trailing, size.width * 0.05),
            buttonsCenter: buttons ? center : nil, buttonsHeight: controls?.subtitleButtonsHeight ?? 0,
            dual: dual || secondary
        )
    }

    #endif

    private var authoredCaptions: some View {
        let pointSize = basePointSize * captionStyle.text.sizeScale.resolved(contentValue: nil)

        return MPVTextSubtitleOverlay(
            snapshot: snapshot,
            videoFrame: videoLayout.videoFrame(in:),
            placementPolicy: .primaryAuthored,
            automaticPlacement: .container,
            spacing: pointSize * 0.25
        ) { region in
            CaptionText(
                region.text,
                baseSize: basePointSize,
                style: captionStyle
            )
            .lineSpacing(pointSize * 0.12)
        }
    }
}
