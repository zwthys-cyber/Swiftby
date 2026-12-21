//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import MediaPlayer
import SwiftUI
import UIKit

extension VideoPlayer.UIContainerViewController {

    func handlePanGesture(
        translation: CGPoint,
        velocity: CGPoint,
        location: CGPoint,
        unitPoint: UnitPoint,
        state: UIGestureRecognizer.State
    ) {
        let finished = state == .ended || state == .cancelled || state == .failed
        defer {
            if finished {
                viewState.levelFeedback.finish()
                viewState.panHandlingAction = nil
                viewState.panRoute = nil
                viewState.didSwipe = false
                viewState.setInteraction(.pan, active: false)
            }
        }
        if state == .began {
            guard checkGestureLock() else { return }
            viewState.cancelTapGesture()
            viewState.setInteraction(.pan, active: true)
            viewState.panHandlingAction = nil
            viewState.panRoute = viewState.isPresentingSupplement ? .panel : nil
            viewState.didSwipe = false
        }
        guard !viewState.isGestureLocked else { return }

        let origin = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
        let size = CGSize(
            width: unitPoint.x > 0 ? location.x / unitPoint.x : view.bounds.width,
            height: unitPoint.y > 0 ? location.y / unitPoint.y : view.bounds.height
        )
        let starting = viewState.panRoute == nil || state == .began
        if viewState.panRoute == nil {
            guard !finished else { return }
            viewState.panRoute = PlayerPanPolicy.route(
                origin: origin, size: size, delta: translation, zoomed: viewState.canPanZoom,
                controls: viewState.isPresentingControls, hasPanel: !viewState.supplements.isEmpty
            )
        }
        guard let route = viewState.panRoute else { return }
        let phase: UIGestureRecognizer.State = starting ? .began : state
        switch route {
        case .ignored: return
        case .panel:
            handleSupplementPanAction(translation: translation, velocity: velocity.y, state: phase)
            return
        case .zoom:
            handleZoomPan(translation: translation, state: phase)
            return
        case .horizontal:
            if Defaults[.VideoPlayer.Gesture.horizontalSwipeAction] != .none {
                if !viewState.didSwipe, state != .cancelled, state != .failed,
                   abs(velocity.x) >= 1200, abs(translation.x) >= 80 {
                    handleSwipeAction(direction: translation.x > 0 ? .right : .left)
                    viewState.didSwipe = true
                }
                return
            }
        case .left, .right: break
        }

        if starting {
            let action: PanGestureAction
            switch route {
            case .horizontal: action = Defaults[.VideoPlayer.Gesture.horizontalPanAction]
            case .left: action = Defaults[.VideoPlayer.Gesture.verticalPanLeftAction]
            case .right: action = Defaults[.VideoPlayer.Gesture.verticalPanRightAction]
            default: return
            }
            let direction: Direction = route == .horizontal
                ? (translation.x > 0 ? .right : .left)
                : (translation.y > 0 ? .down : .up)
            viewState.panHandlingAction = makePanHandlingAction(
                action: action, direction: direction, location: origin
            )
        }
        if let currentAction = viewState.panHandlingAction {
            unpackAndHandlePan(
                handlingState: .init(translation: translation, velocity: velocity, location: location,
                                     unitPoint: unitPoint, gestureState: phase),
                action: currentAction
            )
        }
    }

    private func handleZoomPan(translation: CGPoint, state: UIGestureRecognizer.State) {
        switch state {
        case .began:
            viewState.zoom.beginPan()
            viewState.zoom.updatePan(translation: translation)

        case .changed:
            viewState.zoom.updatePan(translation: translation)

        case .ended:
            viewState.zoom.updatePan(translation: translation)
            fallthrough

        case .cancelled, .failed:
            withAnimation(.spring(response: 0.3, dampingFraction: 1)) {
                viewState.zoom.endPan()
            }

        default:
            break
        }
    }

    private func unpackAndHandlePan(
        handlingState: _PanHandlingState,
        action: some _PanHandlingAction
    ) {
        action.onChange(
            action.startState,
            handlingState,
            viewState
        )
    }

    private func makePanHandlingAction(
        action: PanGestureAction,
        direction: Direction,
        location: CGPoint
    ) -> any _PanHandlingAction {
        let newAction = panActionForGestureAction(for: action)

        func unpackAndSetStartState<Handler: _PanHandlingAction>(
            action: Handler
        ) -> Handler {
            var action = action

            action.startState = _PanStartHandlingState(
                direction: direction,
                location: location,
                value: action.startValue(viewState)
            )

            return action
        }

        return unpackAndSetStartState(action: newAction)
    }

    private func panActionForGestureAction(for gestureAction: PanGestureAction) -> any _PanHandlingAction {
        let isLiveStream = viewState.mediaSession?.item.isLiveStream == true

        switch (gestureAction, isLiveStream) {
        case (.none, _), (.scrub, true), (.slowScrub, true):
            return Self.SupplementPanHandlingAction
        case (.brightness, _):
            return Self.levelAction(volume: false)
        case (.scrub, false):
            return Self.ScrubPanHandlingAction()
        case (.slowScrub, false):
            return Self.ScrubPanHandlingAction(damping: 0.1)
        case (.volume, _):
            return Self.levelAction(volume: true)
        }
    }

    private func handleSwipeAction(direction: Direction) {
        guard viewState.mediaSession?.canSeek == true else { return }

        let jumpProgressObserver = viewState.jumpProgressObserver
        viewState.showProgress()

        if direction == .left {
            let interval = Defaults[.VideoPlayer.jumpBackwardInterval]
            viewState.mediaSession?.seek(by: .zero - (interval.rawValue))
            jumpProgressObserver.jumpBackward()

            viewState.toastProxy.present(
                Text(
                    interval.rawValue * jumpProgressObserver.jumps,
                    format: .minuteSecondsNarrow
                ),
                systemName: "gobackward"
            )
        } else if direction == .right {
            let interval = Defaults[.VideoPlayer.jumpForwardInterval]
            viewState.mediaSession?.seek(by: interval.rawValue)
            jumpProgressObserver.jumpForward()

            viewState.toastProxy.present(
                Text(
                    interval.rawValue * jumpProgressObserver.jumps,
                    format: .minuteSecondsNarrow
                ),
                systemName: "goforward"
            )
        }
    }
}

// MARK: - Pan actions

extension VideoPlayer.UIContainerViewController {

    // MARK: - Brightness

    private static func levelAction(volume: Bool) -> PanHandlingAction<CGFloat> {
        PanHandlingAction<CGFloat>(
            startValue: { state in
                if volume { return CGFloat(AVAudioSession.sharedInstance().outputVolume) }
                return state.containerView?.view.window?.windowScene?.screen.brightness ?? 0.5
            }
        ) { start, pan, state in
            guard pan.gestureState == .began || pan.gestureState == .changed,
                  let view = state.containerView?.view else { return }
            let horizontal = start.direction.isHorizontal
            let extent = horizontal ? view.bounds.width : view.bounds.height
            let target = PlayerPanPolicy.level(
                start: start.value,
                travel: horizontal ? pan.translation.x : -pan.translation.y,
                extent: extent
            )
            let feedback = state.levelFeedback
            let onLeft = horizontal ? !volume : state.panRoute == .left
            if volume {
                guard let slider = feedback.volume.subviews.compactMap({ $0 as? UISlider }).first,
                      slider.isEnabled else {
                    feedback.show(CGFloat(AVAudioSession.sharedInstance().outputVolume),
                                  symbol: "speaker.slash", left: onLeft)
                    return
                }
                slider.setValue(Float(target), animated: false)
                slider.sendActions(for: .valueChanged)
                feedback.show(target, symbol: target == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", left: onLeft)
            } else if let screen = view.window?.windowScene?.screen {
                screen.brightness = target
                feedback.show(target, symbol: "sun.max.fill", left: onLeft)
            }
        }
    }

    // MARK: - Scrub

    private static func ScrubPanHandlingAction(
        damping: CGFloat = 1
    ) -> PanHandlingAction<Duration> {
        PanHandlingAction<Duration>(
            startValue: { viewState in
                viewState.beginScrub()

                return viewState.scrubbedSeconds
            }
        ) { startState, handlingState, viewState in
            if handlingState.gestureState == .cancelled || handlingState.gestureState == .failed {
                viewState.cancelScrub()
                return
            }

            if handlingState.gestureState == .ended {
                viewState.commitScrub()
                return
            }

            guard viewState.mediaSession?.canSeek == true, let runtime = viewState.mediaSession?.item.runtime else { return }

            let translation: CGFloat = {
                if startState.direction.isHorizontal {
                    handlingState.translation.x
                } else {
                    -handlingState.translation.y
                }
            }()

            let totalSize: CGFloat = {
                if startState.direction.isHorizontal {
                    handlingState.location.x / handlingState.unitPoint.x
                } else {
                    handlingState.location.y / handlingState.unitPoint.y
                }
            }()

            viewState.beginScrub()

            guard totalSize.isFinite, totalSize > 0 else { return }

            // Keep long movies controllable. The timeline remains available for large jumps.
            let span = min(runtime.seconds, 120)
            let newSeconds = clamp(
                startState.value.seconds + (translation / totalSize) * span * damping,
                min: 0,
                max: runtime.seconds
            )

            let newSecondsDuration = Duration.seconds(newSeconds)

            viewState.scrubbedSeconds = newSecondsDuration
        }
    }

    // MARK: - Supplement

    private static var SupplementPanHandlingAction: PanHandlingAction<CGFloat> {
        PanHandlingAction<CGFloat>(
            startValue: 0
        ) { _, handlingState, viewState in
            viewState.containerView?.handleSupplementPanAction(
                translation: handlingState.translation,
                velocity: handlingState.velocity.y,
                state: handlingState.gestureState
            )
        }
    }
}
