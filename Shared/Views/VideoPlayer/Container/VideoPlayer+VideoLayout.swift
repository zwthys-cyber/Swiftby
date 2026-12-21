//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension VideoPlayer {

    struct VideoLayout {

        private let videoSize: CGSize
        private let mode: ViewState.AspectMode
        /// 基础渲染尺寸（宽高比 = 视频本身）；拉伸/固定比例靠非等比缩放实现，
        /// 避免播放器表面内部再 letterbox 把拉伸抵消掉。
        let renderSize: CGSize
        let renderScale: CGSize
        let renderOffset: CGSize
        private let zoomFrame: CGRect?

        init(
            videoSize: CGSize,
            viewportSize: CGSize,
            mode: ViewState.AspectMode,
            zoom: VideoZoom = VideoZoom()
        ) {
            self.videoSize = videoSize

            if let geometry = zoom.geometry, let transform = zoom.transform {
                let frame = geometry.frame(at: transform.scale, offset: transform.offset)
                self.mode = .fit
                self.renderSize = geometry.fitFrame.size
                self.renderScale = CGSize(width: transform.scale, height: transform.scale)

                self.renderOffset = CGSize(
                    width: frame.midX - geometry.viewportSize.width / 2,
                    height: frame.midY - geometry.viewportSize.height / 2
                )

                self.zoomFrame = frame
            } else {
                let geometry = Self.renderGeometry(videoSize: videoSize, viewportSize: viewportSize, mode: mode)
                self.mode = mode
                self.renderSize = geometry.size
                self.renderScale = geometry.scale
                self.renderOffset = .zero
                self.zoomFrame = nil
            }
        }

        /// 某模式下画面最终显示尺寸（居中于视口）
        private static func targetSize(
            videoSize: CGSize,
            viewportSize: CGSize,
            mode: ViewState.AspectMode
        ) -> CGSize {
            guard viewportSize.width > 0, viewportSize.height > 0 else { return viewportSize }

            switch mode {
            case .stretch:
                return viewportSize
            case .original:
                // 1pt = 1 像素的原始尺寸；比屏幕大时居中裁切，可捏合缩放查看
                return videoSize.width > 0 && videoSize.height > 0 ? videoSize : viewportSize
            case .ratio16x9, .ratio4x3:
                guard let ratio = mode.forcedAspectRatio else { return viewportSize }
                let width = min(viewportSize.width, viewportSize.height * ratio)
                return CGSize(width: width, height: width / ratio)
            case .fit, .fill:
                guard let aspectRatio = videoSize.aspectRatio else { return viewportSize }
                let height = viewportSize.width / aspectRatio
                guard height.isFinite, height > 0 else { return viewportSize }
                let heightScale = viewportSize.height / height
                let scale = mode == .fill ? max(1, heightScale) : min(1, heightScale)
                return CGSize(width: viewportSize.width * scale, height: height * scale)
            }
        }

        private static func renderGeometry(
            videoSize: CGSize,
            viewportSize: CGSize,
            mode: ViewState.AspectMode
        ) -> (size: CGSize, scale: CGSize) {
            guard let aspectRatio = videoSize.aspectRatio, viewportSize.aspectRatio != nil else {
                return (viewportSize, CGSize(width: 1, height: 1))
            }

            let baseHeight = viewportSize.width / aspectRatio
            guard baseHeight.isFinite, baseHeight > 0 else {
                return (viewportSize, CGSize(width: 1, height: 1))
            }

            let base = CGSize(width: viewportSize.width, height: baseHeight)
            let target = targetSize(videoSize: videoSize, viewportSize: viewportSize, mode: mode)
            return (
                base,
                CGSize(width: target.width / base.width, height: target.height / base.height)
            )
        }

        func videoFrame(in bounds: CGRect) -> CGRect {
            if let zoomFrame {
                return zoomFrame.offsetBy(dx: bounds.minX, dy: bounds.minY)
            }

            let size = Self.targetSize(videoSize: videoSize, viewportSize: bounds.size, mode: mode)
            guard size.width.isFinite, size.height.isFinite else { return bounds }

            return CGRect(
                x: bounds.midX - size.width / 2,
                y: bounds.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }

        #if os(iOS)
        static func padding(
            notch: NotchMeasurement?,
            mode: ViewState.AspectMode
        ) -> EdgeInsets {
            guard mode == .fit, let notch, notch.cutout != nil else { return .init() }

            let insets = notch.insets
            let horizontalInset = max(insets.leading, insets.trailing)

            return EdgeInsets(
                top: insets.top,
                leading: horizontalInset,
                bottom: insets.bottom,
                trailing: horizontalInset
            )
        }
        #endif
    }

    struct VideoViewport<Content: View>: View {

        @Environment(ViewState.self)
        private var viewState

        let videoSize: () -> CGSize

        @ContentBuilder
        let content: (VideoLayout) -> Content

        @ContentBuilder
        private var viewport: some View {
            GeometryReader { viewport in
                content(VideoLayout(
                    videoSize: videoSize(),
                    viewportSize: viewport.size,
                    mode: viewState.aspectMode,
                    zoom: viewState.zoom
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transaction { transaction in
                    if viewState.zoom.isInteracting {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
            }
        }

        @ContentBuilder
        var body: some View {
            #if os(iOS)
            NotchReader { notchMeasurement in
                GeometryReader { geometry in
                    let fitInsets = VideoLayout.padding(notch: notchMeasurement, mode: .fit)

                    let zoomGeometry = VideoZoom.Geometry(
                        videoSize: videoSize(),
                        viewportSize: geometry.size,
                        fitViewport: CGRect(
                            x: fitInsets.leading,
                            y: fitInsets.top,
                            width: geometry.size.width - fitInsets.leading - fitInsets.trailing,
                            height: geometry.size.height - fitInsets.top - fitInsets.bottom
                        )
                    )

                    viewport
                        .padding(viewState.zoom.transform == nil && viewState.aspectMode == .fit ? fitInsets : .init())
                        .opacity(viewState.aspectMode != .fit || notchMeasurement != nil ? 1 : 0)
                        .animation(.easeInOut(duration: 0.2), value: viewState.aspectMode)
                        .onChange(of: zoomGeometry, initial: true) { _, value in
                            if viewState.zoom.geometry != value {
                                // Preserve zoom across geometry changes;
                                // resetting here snapped the picture.
                                viewState.zoom = VideoZoom(geometry: value, preserving: viewState.zoom)
                            }
                        }
                }
                .ignoresSafeArea(.container)
            }
            #else
            viewport
                .animation(.easeInOut(duration: 0.2), value: viewState.aspectMode)
                .ignoresSafeArea(.container)
            #endif
        }
    }
}
