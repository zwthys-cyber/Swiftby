//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import Defaults
import Foundation
import IdentifiedCollections
import SwiftUI

extension VideoPlayer {

    @MainActor
    @Observable
    final class ViewState {

        var layoutSize: CGSize = .zero
        var systemInsets: EdgeInsets = .zero

        var supplementInsets: EdgeInsets {
            #if os(tvOS)
            systemInsets.max(ViewLayout.platformDefault.edgePadding)
            #else
            EdgeInsets(top: 0, leading: systemInsets.leading, bottom: systemInsets.bottom, trailing: systemInsets.trailing)
            #endif
        }

        #if os(iOS)
        var supplementHeight: CGFloat = 0
        var supplementVisibleHeight: CGFloat = 0
        var playbackButtonsInsets: EdgeInsets = .zero
        var subtitleProgressHeight: CGFloat = 0
        var subtitleButtonsHeight: CGFloat = 92
        #endif

        enum Presentation: Equatable {

            case hidden
            case progress
            case controls
            case supplement(String, showsPlaybackButtons: Bool = true)
        }

        enum Element {

            case progress
            case toolbar
            case playbackButtons
            case supplements
            case dimming
        }

        /// 画面比例模式：适应/填充裁切/拉伸铺满/固定比例/原始尺寸。
        /// 渲染层用非等比缩放实现拉伸与固定比例，捏合缩放与之独立。
        enum AspectMode: String, CaseIterable, Identifiable {

            case fit
            case fill
            case stretch
            case ratio16x9
            case ratio4x3
            case original

            var id: String { rawValue }

            var displayName: String {
                switch self {
                case .fit: L10n.aspectModeFit
                case .fill: L10n.aspectModeFill
                case .stretch: L10n.aspectModeStretch
                case .ratio16x9: "16:9"
                case .ratio4x3: "4:3"
                case .original: L10n.aspectModeOriginal
                }
            }

            /// 固定比例模式的目标宽高比；其余模式为 nil
            var forcedAspectRatio: CGFloat? {
                switch self {
                case .ratio16x9: 16.0 / 9.0
                case .ratio4x3: 4.0 / 3.0
                default: nil
                }
            }

            var next: AspectMode {
                let all = Self.allCases
                let index = all.firstIndex(of: self) ?? 0
                return all[(index + 1) % all.count]
            }

            private static let defaultsKey = "videoPlayerAspectMode"

            static var persisted: AspectMode {
                UserDefaults.standard.string(forKey: defaultsKey)
                    .flatMap(AspectMode.init(rawValue:)) ?? .fit
            }

            func persist() {
                UserDefaults.standard.set(rawValue, forKey: Self.defaultsKey)
            }
        }

        enum Interaction: Hashable {

            case pan
            case pinch
            case speedBoost
            case button(UUID)
            case menu(UUID)
        }

        enum Focus {

            static let progress = "player.progress"
            static let controls = "player.controls"
            static let supplementTabs = "player.supplementTabs"

            static func action(_ id: String) -> String {
                "player.action.\(id)"
            }

            static func supplementContent(_ id: String) -> String {
                "player.supplementContent.\(id)"
            }
        }

        private var visibleOverlayActionStore: VideoPlayerOverlayActionStore? {
            guard presentation == .hidden, !isGestureLocked, !isScrubbing else { return nil }

            return mediaSession?.playbackItem?.overlayActions
        }

        var overlayActions: IdentifiedArrayOf<VideoPlayerOverlayAction> {
            visibleOverlayActionStore?.actions ?? []
        }

        var isOverlayActionFocused: Bool {
            overlayActions.contains { focusCoordinator.focusedIDs.contains($0.focusID) }
        }

        func performOverlayAction(_ id: UUID) {
            overlayActions[id: id]?.action()
        }

        func dismissOverlayAction(_ id: UUID) {
            visibleOverlayActionStore?.dismiss(id)
        }

        #if os(tvOS)
        private func focusPlaybackControls() {
            focusCoordinator.focus(mediaSession?.item.isLiveStream == true ? Focus.controls : Focus.progress)
        }

        func updateOverlayActionFocus(previousIDs: [String] = []) {
            guard !isPresentingCloseConfirmation,
                  containerView?.presentedViewController == nil
            else { return }

            if let first = overlayActions.first {
                if !isOverlayActionFocused {
                    focusCoordinator.focus(first.focusID)
                }
            } else if isPresentingProgress,
                      !focusCoordinator.focusedIDs.isDisjoint(with: previousIDs) ||
                      !focusCoordinator.lastFocusedIDs.isDisjoint(with: previousIDs) {
                focusPlaybackControls()
            }
        }
        #endif

        private(set) var presentation: Presentation = .hidden

        private(set) var aspectMode: AspectMode = .persisted

        var zoom = VideoZoom()

        var canPanZoom: Bool {
            !isGestureLocked && !isPresentingSupplement && zoom.canPan
        }

        func resetZoom() {
            if zoom.isPanning {
                setInteraction(.pan, active: false)
            }

            zoom.reset()
            setInteraction(.pinch, active: false)
        }

        var isGestureLocked: Bool = false {
            didSet {
                if isGestureLocked {
                    cancelScrub()
                    zoom.endInteraction()
                    setInteraction(.pan, active: false)
                    setInteraction(.pinch, active: false)
                    hideControls()
                }
            }
        }

        var isBeingDismissed = false
        var isCompact: Bool = false

        var isTabletop: Bool = false {
            didSet {
                guard isTabletop != oldValue else { return }

                if isTabletop {
                    showControls()
                } else {
                    refreshAutoDismiss()
                }
            }
        }

        var isScrubbing: Bool {
            scrubPosition != nil
        }

        var selectedSupplementID: String? {
            get {
                guard case let .supplement(id, _) = presentation else { return nil }

                return id
            }
            set {
                guard !isGestureLocked, newValue != selectedSupplementID else { return }

                transition(to: newValue.map { .supplement($0) } ?? .controls)
            }
        }

        var selectedSupplement: (any VideoPlayerSupplement)? {
            guard let selectedSupplementID else { return nil }

            return supplements.first { $0.id == selectedSupplementID }
        }

        private(set) var guestSupplement: (any VideoPlayerSupplement)?

        var supplements: [any VideoPlayerSupplement] {
            if let guestSupplement {
                return [guestSupplement]
            }

            guard let mediaSession, let item = mediaSession.playbackItem else { return [] }

            var selected = Defaults[.VideoPlayer.supplements].compactMap {
                $0.makeSupplement(for: item, queue: mediaSession.queue)
            }

            if item.baseItem.isLiveStream, Defaults[.Experimental.videoPlayerEPG] {
                selected.append(EPGSupplement())
            }

            return selected
        }

        var singleSupplement: (any VideoPlayerSupplement)? {
            let supplements = supplements

            return supplements.count == 1 ? supplements.first : nil
        }

        func presentGuestSupplement(_ supplement: some VideoPlayerSupplement) {
            guard !isGestureLocked else { return }

            guestSupplement = supplement
            transition(to: .supplement(supplement.id))
        }

        #if os(tvOS)
        private var pendingSupplementFocusID: String?

        var isSupplementFocusPending: Bool {
            pendingSupplementFocusID != nil
        }

        /// The host fade and container slide can finish in either order. Keep the request
        /// pending until the preferred control receives focus after these transitions.
        func focusSupplementIfNeeded(_ id: String) {
            guard pendingSupplementFocusID == id,
                  let selectedSupplement,
                  selectedSupplement.id == id
            else { return }

            containerView?.focusSupplementContent()
            focusCoordinator.focus(selectedSupplement.preferredFocusID)
        }
        #endif

        var isPresentingSupplement: Bool {
            selectedSupplementID != nil
        }

        var isPresentingFullScreenSupplement: Bool {
            !isCompact && selectedSupplement?.presentationStyle == .expanded
        }

        var isPresentingControls: Bool {
            presentation == .controls || isPresentingSupplement
        }

        var isPresentingProgress: Bool {
            guard !isGestureLocked else {
                return false
            }

            return isScrubbing || presentation == .progress || presentation == .controls
        }

        var isProgressBarFocused: Bool {
            focusCoordinator.focusedIDs.contains(Focus.progress)
        }

        var isFocusOutsidePlayer: Bool {
            focusCoordinator.focusedIDs.isEmpty && focusCoordinator.lastFocusedIDs.isNotEmpty
        }

        var presentationControllerShouldDismiss: Bool {
            #if os(iOS)
            // A full-screen interactive dismissal can intercept a downward level drag.
            guard Defaults[.VideoPlayer.Gesture.verticalPanLeftAction] == .none,
                  Defaults[.VideoPlayer.Gesture.verticalPanRightAction] == .none else { return false }
            #endif
            return presentation == .controls && !isScrubbing && interactions.isEmpty
        }

        /// Layout and interaction affect visibility, without writing another state.
        var visibleElements: Set<Element> {
            guard !isGestureLocked else { return [] }

            if isScrubbing {
                return [.progress]
            }

            switch presentation {
            case .hidden:
                return []

            case .progress:
                return [.progress]

            case .controls:
                var elements: Set<Element> = [.progress, .toolbar, .playbackButtons, .dimming]

                if supplements.isNotEmpty {
                    elements.insert(.supplements)
                }

                return elements

            case let .supplement(_, showsPlaybackButtons):
                if ViewLayout.platformDefault.isLarge {
                    return [.supplements, .dimming]
                }

                if isCompact {
                    return showsPlaybackButtons
                        ? [.toolbar, .playbackButtons, .supplements, .dimming]
                        : [.toolbar, .supplements]
                }

                return isPresentingFullScreenSupplement
                    ? [.supplements, .dimming]
                    : [.toolbar, .supplements, .dimming]
            }
        }

        var originalPlaybackRate: Double?

        let focusCoordinator: FocusCoordinator = .init()
        let jumpProgressObserver: JumpProgressObserver = .init()

        private var scrubPosition: Duration? {
            didSet {
                if (oldValue == nil) != (scrubPosition == nil) {
                    freezePlaybackTimeIfHidden()
                    refreshAutoDismiss()
                }
            }
        }

        private var hiddenPlaybackSeconds: Duration = .zero

        /// Keep hidden progress mounted without observing the live timeline.
        /// Playback actions and new scrubs must still use the session's time.
        var playbackSeconds: Duration {
            isPresentingProgress ? mediaSession?.seconds ?? .zero : hiddenPlaybackSeconds
        }

        var scrubbedSeconds: Duration {
            get {
                scrubPosition ?? playbackSeconds
            }
            set {
                guard isScrubbing else { return }

                scrubPosition = newValue
            }
        }

        let toastProxy: ToastProxy = .init()

        @ObservationIgnored
        weak var containerView: VideoPlayer.UIContainerViewController?
        private(set) weak var mediaSession: MediaSession?

        private let timer: PokeIntervalTimer
        private var interactions: Set<Interaction> = []
        @ObservationIgnored
        private var cancellables: Set<AnyCancellable> = []
        @ObservationIgnored
        private var sessionObservations: Set<AnyCancellable> = []

        #if os(iOS)
        var showsSubtitleSearch = false
        var panHandlingAction: (any _PanHandlingAction)?
        @ObservationIgnored var panRoute: PlayerPanPolicy.Route?
        let levelFeedback = PlayerLevelFeedback()
        var didSwipe: Bool = false
        var lastTapLocation: CGPoint?

        var isAccessibilityFocusOnVideo: Bool = false {
            didSet { refreshAutoDismiss() }
        }

        func cancelTapGesture() {
            lastTapLocation = nil
            jumpProgressObserver.timer.stop()
            jumpProgressObserver.reset()
        }
        #endif

        #if os(tvOS)
        var isPresentingCloseConfirmation: Bool = false {
            didSet {
                refreshAutoDismiss()
            }
        }

        #endif

        private(set) var scrubOriginSeconds: Duration?

        func beginScrub() {
            guard !isScrubbing, !isGestureLocked, mediaSession?.canSeek == true else { return }

            scrubOriginSeconds = mediaSession?.seconds
            scrubPosition = scrubOriginSeconds
        }

        func commitScrub(resumePlayback: Bool = false) {
            guard isScrubbing else { return }

            mediaSession?.seek(to: scrubbedSeconds)

            if resumePlayback {
                mediaSession?.setPlaybackRequestStatus(status: .playing)
            }

            scrubPosition = nil
            scrubOriginSeconds = nil
        }

        func cancelScrub() {
            guard isScrubbing else { return }

            scrubPosition = nil
            scrubOriginSeconds = nil
        }

        init(timer: PokeIntervalTimer? = nil) {
            self.timer = timer ?? .init(defaultInterval: ViewLayout.platformDefault.isLarge ? 10 : 5)

            self.timer
                .sink { [weak self] in
                    guard let self, canAutoDismiss else { return }

                    // UIKit presentations do not all participate in SwiftUI focus.
                    if containerView?.presentedViewController != nil {
                        refreshAutoDismiss()
                        return
                    }

                    withAnimation(.linear(duration: 0.25)) {
                        self.hideControls()
                    }
                }
                .store(in: &cancellables)

            focusCoordinator.$focusedIDs
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] focusedIDs in
                    guard let self else { return }

                    #if os(tvOS)
                    if let supplement = self.selectedSupplement,
                       self.pendingSupplementFocusID == supplement.id,
                       focusedIDs.contains(supplement.preferredFocusID) {
                        self.pendingSupplementFocusID = nil
                    }
                    #endif

                    self.refreshAutoDismiss()
                }
                .store(in: &cancellables)

            #if os(iOS)
            jumpProgressObserver.timer
                .sink { [weak self] in
                    self?.lastTapLocation = nil
                }
                .store(in: &cancellables)
            #endif
        }

        isolated deinit {}

        func connect(mediaSession: MediaSession) {
            sessionObservations.removeAll()
            self.mediaSession = mediaSession
            freezePlaybackTimeIfHidden()

            var previousItem = mediaSession.playbackItem
            playbackItemDidChange()

            Task { [weak self, weak mediaSession] in
                let items = ObservableValues { [weak mediaSession] in
                    mediaSession?.playbackItem
                }

                for await item in items {
                    guard !Task.isCancelled else { return }
                    guard item === mediaSession?.playbackItem, item !== previousItem else { continue }

                    previousItem = item
                    self?.playbackItemDidChange()
                }
            }
            .store(in: &sessionObservations)

            var previousStatus = mediaSession.playbackRequestStatus
            playbackRequestStatusDidChange(previousStatus)

            Task { [weak self, weak mediaSession] in
                let statuses = ObservableValues { [weak mediaSession] in
                    mediaSession?.playbackRequestStatus
                }

                for await status in statuses {
                    guard !Task.isCancelled else { return }
                    guard status == mediaSession?.playbackRequestStatus, let status, status != previousStatus else { continue }

                    previousStatus = status
                    self?.playbackRequestStatusDidChange(status)
                }
            }
            .store(in: &sessionObservations)

            var previousActivity = (mediaSession.activity, mediaSession.canSeek)
            playbackActivityDidChange(canSeek: previousActivity.1)

            Task { [weak self, weak mediaSession] in
                let activities = ObservableValues { [weak mediaSession] in
                    (mediaSession?.activity, mediaSession?.canSeek == true)
                }

                for await activity in activities {
                    guard !Task.isCancelled else { return }
                    guard let mediaSession,
                          activity == (mediaSession.activity, mediaSession.canSeek),
                          previousActivity != activity else { continue }

                    previousActivity = activity
                    self?.playbackActivityDidChange(canSeek: activity.1)
                }
            }
            .store(in: &sessionObservations)
        }

        private func playbackItemDidChange() {
            if let selectedSupplementID {
                if supplements.contains(where: { $0.id == selectedSupplementID }) {
                    transition(to: presentation)
                } else {
                    self.selectedSupplementID = nil
                }
            }

            if supplements.isEmpty {
                containerView?.cancelSupplementPan()
            }

            cancelScrub()
            freezePlaybackTimeIfHidden()

            if let rate = originalPlaybackRate {
                mediaSession?.rate = rate
                originalPlaybackRate = nil
            }

            setInteraction(.speedBoost, active: false)

            #if os(iOS)
            cancelTapGesture()
            panHandlingAction = nil
            panRoute = nil
            levelFeedback.reset()
            setInteraction(.pan, active: false)
            #endif

            // Keep the user's persisted aspect mode across item changes;
            // only the pinch zoom resets for the new item.
            resetZoom()
        }

        private func playbackRequestStatusDidChange(_ status: MediaSession.PlaybackRequestStatus) {
            #if os(tvOS)
            if status == .paused, presentation == .hidden {
                showControls()
            }
            #endif

            refreshAutoDismiss()
        }

        private func playbackActivityDidChange(canSeek: Bool) {
            if !canSeek {
                cancelScrub()
            }

            refreshAutoDismiss()
        }

        func disconnect() {
            sessionObservations.removeAll()
            cancelScrub()
            timer.stop()

            #if os(iOS)
            cancelTapGesture()
            panHandlingAction = nil
            panRoute = nil
            levelFeedback.reset()
            setInteraction(.pan, active: false)
            #endif

            mediaSession = nil
            hiddenPlaybackSeconds = .zero
        }

        func fillVideo() {
            setAspectMode(.fill)
        }

        func fitVideo() {
            setAspectMode(.fit)
        }

        var isVideoEnlarged: Bool {
            zoom.transform.map { $0.scale > 1 } ?? (aspectMode != .fit)
        }

        /// 切换画面比例模式并记住选择；捏合缩放重置，模式本身不受缩放影响
        func setAspectMode(_ mode: AspectMode, announce: Bool = true) {
            resetZoom()
            aspectMode = mode
            mode.persist()
            if announce {
                toastProxy.present(L10n.aspectModeToast(mode.displayName), systemName: "aspectratio")
            }
        }

        /// 尺寸按钮/双击/快捷键：依次循环六种比例模式
        func cycleAspectMode() {
            setAspectMode(aspectMode.next)
        }

        #if os(iOS)
        func rotate() {
            containerView?.rotate()
        }
        #endif

        func showControls() {
            guard !isGestureLocked else { return }

            if !isPresentingControls {
                transition(to: .controls)
            } else {
                refreshAutoDismiss()
            }
        }

        /// Reveal the least UI needed for a seek, retaining an already open overlay.
        func showProgress(keepingControls: Bool = true) {
            guard !isGestureLocked else { return }

            if presentation == .hidden || !keepingControls {
                transition(to: .progress)
            } else {
                refreshAutoDismiss()
            }
        }

        func hideControls() {
            transition(to: .hidden)
        }

        func toggleControls() {
            if isPresentingControls {
                hideControls()
            } else {
                showControls()
            }
        }

        func togglePlaybackButtons() {
            guard isCompact, case let .supplement(id, showsPlaybackButtons) = presentation else { return }

            transition(to: .supplement(id, showsPlaybackButtons: !showsPlaybackButtons))
        }

        func setInteraction(_ interaction: Interaction, active: Bool) {
            if active {
                interactions.insert(interaction)
            } else {
                interactions.remove(interaction)
            }

            refreshAutoDismiss()
        }

        private var canAutoDismiss: Bool {
            guard presentation != .hidden,
                  !isTabletop,
                  !isScrubbing,
                  !isPresentingSupplement,
                  interactions.isEmpty,
                  mediaSession?.activity == nil,
                  mediaSession?.playbackRequestStatus != .paused else { return false }

            #if os(iOS)
            // With an assistive technology, the controls are dismissed by
            // resting focus on the video, so they must not fade while being read.
            let isAssistiveTechnologyRunning = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
            guard !isAssistiveTechnologyRunning || isAccessibilityFocusOnVideo else { return false }

            #endif

            #if os(tvOS)
            // Menus take focus out of the player, including nested system menus.
            // Resume the countdown only after focus returns to our controls.
            guard !isPresentingCloseConfirmation,
                  !isFocusOutsidePlayer
            else { return false }

            #endif

            return true
        }

        private var autoDismissInterval: TimeInterval {
            #if os(tvOS)
            // Short interval for progress only
            presentation == .progress ? 2 : 10
            #else
            5
            #endif
        }

        func refreshAutoDismiss() {
            if canAutoDismiss {
                timer.poke(interval: autoDismissInterval)
            } else {
                timer.stop()
            }
        }

        private func transition(to presentation: Presentation) {
            #if os(iOS)
            // A presentation change outside the tap handler ends the tap sequence.
            if self.presentation != presentation {
                lastTapLocation = nil
            }
            #endif

            if case .supplement = presentation {
                resetZoom()
            }

            let wasPresentingSupplement = isPresentingSupplement
            let wasPresentingProgress = isPresentingProgress
            let previousSupplementID = selectedSupplementID

            self.presentation = presentation
            freezePlaybackTimeIfHidden()

            if selectedSupplementID != guestSupplement?.id {
                guestSupplement = nil
            }

            #if os(tvOS)
            if selectedSupplementID != previousSupplementID {
                pendingSupplementFocusID = singleSupplement?.id == selectedSupplementID ? selectedSupplementID : nil
            }
            #endif

            if wasPresentingSupplement || isPresentingSupplement {
                containerView?.presentSupplementContainer(isPresentingSupplement)
            }

            #if os(tvOS)
            if isPresentingProgress, !wasPresentingProgress {
                focusPlaybackControls()
            }
            #endif

            refreshAutoDismiss()
        }

        private func freezePlaybackTimeIfHidden() {
            guard !isPresentingProgress else {
                return
            }

            hiddenPlaybackSeconds = mediaSession?.seconds ?? .zero
        }
    }
}
