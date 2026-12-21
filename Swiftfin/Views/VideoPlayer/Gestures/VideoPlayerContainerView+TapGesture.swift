//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import SwiftUI

// TODO: multitap refinements
//       - don't increment jump progress if hit ends
//       - verify if ending media

extension VideoPlayer.UIContainerViewController {

    func checkGestureLock() -> Bool {
        if viewState.isGestureLocked {
            viewState.toastProxy.present(
                L10n.pressAndHoldToUnlock,
                systemName: VideoPlayerActionButton.gestureLock.systemImage
            )

            return false
        }

        return true
    }

    func handleTapGesture(
        location: CGPoint,
        unitPoint: UnitPoint,
        count: Int
    ) {
        if count == 1 {
            guard checkGestureLock() else { return }

            handleSingleTapGesture(
                location: location,
                unitPoint: unitPoint
            )
        }

        if count == 2 {
            handleDoubleTouchGesture(
                location: location,
                unitPoint: unitPoint
            )
        }
    }

    private func handleSingleTapGesture(
        location: CGPoint,
        unitPoint: UnitPoint
    ) {
        let action = Defaults[.VideoPlayer.Gesture.multiTapGesture]
        let canMultiTap = action != .none && !viewState.isPresentingSupplement

        guard canMultiTap else {
            viewState.cancelTapGesture()
            performSingleTapGesture()
            return
        }

        let jumpProgressObserver = viewState.jumpProgressObserver
        let width = unitPoint.x > 0 ? location.x / unitPoint.x : view.bounds.width
        let zone = PlayerPanPolicy.tapZone(x: location.x, width: width)
        let lastZone = viewState.lastTapLocation.map { PlayerPanPolicy.tapZone(x: $0.x, width: width) }
        if lastZone == zone, zone == .center || viewState.mediaSession?.canSeek == true {
            if zone == .center {
                viewState.cancelTapGesture()
                viewState.mediaSession?.togglePlayPause()
                return
            }
            viewState.hideControls()
            let backward = zone == .left
            let interval = backward ? Defaults[.VideoPlayer.jumpBackwardInterval] : Defaults[.VideoPlayer.jumpForwardInterval]
            viewState.mediaSession?.seek(by: backward ? .zero - interval.rawValue : interval.rawValue)
            viewState.toastProxy.present(
                Text(interval.rawValue * jumpProgressObserver.jumps, format: .minuteSecondsNarrow),
                systemName: backward ? "gobackward" : "goforward"
            )
        } else {
            viewState.cancelTapGesture()
            performSingleTapGesture()
        }

        viewState.lastTapLocation = location
        if zone == .left {
            jumpProgressObserver.jumpBackward(interval: 0.35)
        } else {
            jumpProgressObserver.jumpForward(interval: 0.35)
        }
    }

    private func performSingleTapGesture() {
        if viewState.isPresentingSupplement {
            if viewState.isCompact {
                viewState.togglePlaybackButtons()
            } else {
                viewState.selectedSupplementID = nil
            }
        } else {
            viewState.toggleControls()
        }
    }

    private func handleDoubleTouchGesture(
        location: CGPoint,
        unitPoint: UnitPoint
    ) {
        viewState.cancelTapGesture()
        let action = Defaults[.VideoPlayer.Gesture.doubleTouchGesture]

        switch action {
        case .none:
            ()

        case .aspectFill:
            guard checkGestureLock() else { return }

            viewState.cycleAspectMode()

        case .gestureLock:
            if viewState.isGestureLocked {
                viewState.isGestureLocked = false

                viewState.toastProxy.present(
                    L10n.gesturesUnlocked,
                    systemName: VideoPlayerActionButton.gestureLock.secondarySystemImage
                )
            } else {
                viewState.isGestureLocked = true

                viewState.toastProxy.present(
                    L10n.gesturesLocked,
                    systemName: VideoPlayerActionButton.gestureLock.systemImage
                )
            }

        case .pausePlay:
            guard checkGestureLock() else { return }

            viewState.mediaSession?.togglePlayPause()
        }
    }

    func handleLongPressGesture(
        location: CGPoint,
        unitPoint: UnitPoint,
        state: UILongPressGestureRecognizer.State
    ) {
        if state == .began {
            viewState.cancelTapGesture()
        }

        guard !viewState.isGestureLocked else {
            guard state == .began else { return }

            viewState.isGestureLocked = false

            viewState.toastProxy.present(
                L10n.gesturesUnlocked,
                systemName: VideoPlayerActionButton.gestureLock.secondarySystemImage
            )

            return
        }

        let action = Defaults[.VideoPlayer.Gesture.longPressAction]

        switch action {
        case .none:
            ()

        case .gestureLock:
            guard state == .began else { return }

            viewState.isGestureLocked = true

            viewState.toastProxy.present(
                L10n.gesturesLocked,
                systemName: VideoPlayerActionButton.gestureLock.systemImage
            )

        case .playbackSpeed:
            guard viewState.mediaSession?.item.isLiveStream == false else { return }

            switch state {
            case .began:
                guard viewState.mediaSession?.canControlPlayback == true else { return }

                viewState.originalPlaybackRate = viewState.mediaSession?.rate

                let multiplier = Defaults[.VideoPlayer.Gesture.longPressSpeedMultiplier]

                viewState.mediaSession?.rate = multiplier.rawValue

                viewState.toastProxy.present(
                    multiplier.displayText,
                    systemName: "forward.fill"
                )

            case .ended, .cancelled:
                guard let originalRate = viewState.originalPlaybackRate else { return }

                viewState.mediaSession?.rate = originalRate

                viewState.originalPlaybackRate = nil

                viewState.toastProxy.present(
                    Text(originalRate, format: .playbackRate),
                    systemName: "forward.fill"
                )

            default:
                break
            }
        }
    }
}
