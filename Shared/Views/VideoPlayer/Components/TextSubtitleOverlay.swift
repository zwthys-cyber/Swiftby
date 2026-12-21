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
            let bands = captionBands(size: size, secondary: !secondary.isEmpty)
            let font = min(basePointSize, max(10, size.width / 20), max(10, size.height / 14))
            ZStack(alignment: .topLeading) {
                if !secondary.isEmpty {
                    caption(secondary, rect: bands.upper, size: font * 0.92, top: true)
                }
                if !primary.isEmpty {
                    caption(primary, rect: bands.lower, size: font, top: false)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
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

    private func caption(_ text: String, rect: CGRect, size: CGFloat, top: Bool) -> some View {
        let anchor: UnitPoint = top ? .top : .bottom
        return CaptionText(text, baseSize: size, style: captionStyle)
            .multilineTextAlignment(.center)
            .lineSpacing(size * 0.12)
            .frame(width: rect.width)
            .fixedSize(horizontal: false, vertical: true)
            .visualEffect { content, geometry in
                content.scaleEffect(min(1, rect.height / max(1, geometry.size.height)), anchor: anchor)
            }
            .frame(width: rect.width, height: rect.height, alignment: top ? .top : .bottom)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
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
