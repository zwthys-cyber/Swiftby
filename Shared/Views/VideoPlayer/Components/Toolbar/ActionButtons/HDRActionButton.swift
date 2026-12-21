//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import JellyfinAPI
import MPVUI
import SwiftUI

struct HDRModeChoices: View {
    @Binding var selection: HDRPlaybackMode

    private func choice(_ mode: HDRPlaybackMode) -> some View {
        Button {
            selection = mode
        } label: {
            if selection == mode {
                Label(mode.localizedName, systemImage: "checkmark")
            } else {
                Text(mode.localizedName)
            }
        }
    }

    var body: some View {
        choice(.automatic)
        choice(.off)
        Menu(L10n.advanced) {
            choice(.always)
            Text(L10n.hdrAlwaysHint)
        }
    }
}

@MainActor
private struct HDRReadout {
    let session: MediaSession

    var engine: MPVMediaPlayer? { session.player as? MPVMediaPlayer }
    var stream: MediaStream? { session.playbackItem?.videoStreams.first }
    var status: MPVHDRStatus? { engine?.player.mediaInformation.hdr }

    var suspicious: Bool {
        let file = stream
        let transfer = file?.colorTransfer?.lowercased() ?? ""
        let highRange = ["smpte2084", "arib-std-b67", "pq", "hlg"].contains(transfer)
        if file?.videoRangeType == .doviInvalid || HDRSignalCheck.suspicious(
            codec: file?.codec, depth: file?.bitDepth,
            hdr: highRange || file?.videoRangeType?.isHDR == true || file?.videoRange == .hdr,
            dolbyVisionProfile: file?.dvProfile
        ) { return true }
        guard let source = status?.source else { return false }
        return HDRSignalCheck.suspicious(
            codec: engine?.player.mediaInformation.videoCodec,
            depth: source.bitDepth, hdr: source.isHDR, dolbyVisionProfile: source.dolbyVisionProfile
        )
    }

    var sourceText: String {
        var fields = [String]()
        if let codec = stream?.codec { fields.append(codec.uppercased()) }
        if let bits = stream?.bitDepth { fields.append("\(bits)-bit") }
        if let profile = stream?.dvProfile {
            fields.append("Dolby Vision P\(profile)")
        } else if let name = stream?.videoRangeType?.rawValue ?? stream?.videoRange?.rawValue {
            fields.append(name)
        }
        if let transfer = stream?.colorTransfer?.lowercased(), transfer == "smpte2084" { fields.append("PQ") }
        return fields.isEmpty ? L10n.unknown : fields.joined(separator: " · ")
    }

    var signal: String {
        guard let source = status?.source else { return L10n.unknown }
        var fields = [String]()
        if let transfer = source.transferFunction.mpvValue { fields.append(transfer.uppercased()) }
        if let bits = source.bitDepth { fields.append("\(bits)-bit") }
        if let primaries = source.primaries { fields.append(primaries.uppercased()) }
        return fields.isEmpty ? L10n.unknown : fields.joined(separator: " · ")
    }

    var screen: String? {
        switch status?.presentation.actualDynamicRange {
        case .hdr: return "HDR"
        case .constrainedHDR: return L10n.hdrLimited
        case .sdr: return "SDR"
        default: return nil
        }
    }

    var target: String? {
        switch status?.presentation.configuredDynamicRange {
        case .hdr: return "HDR"
        case .constrainedHDR: return L10n.hdrLimited
        case .sdr: return "SDR"
        case .automatic: return L10n.auto
        default: return nil
        }
    }

    var summary: String {
        if suspicious { return L10n.hdrBadTag }
        if let screen { return screen }
        if let target { return "\(L10n.hdrTargetOnly) · \(target)" }
        return L10n.hdrNoScreen
    }

    var fallback: String? {
        guard let reason = status?.presentation.fallbackReason else { return nil }
        switch reason {
        case .displayDoesNotSupportHDR: return L10n.hdrDisplayUnsupported
        case .insufficientCurrentHeadroom: return L10n.hdrHeadroom
        default: return L10n.hdrFallback
        }
    }
}

extension VideoPlayer.PlaybackControls.Toolbar.ActionButtons {
    struct HDRMenu: View {
        @Environment(VideoPlayer.ViewState.self) private var viewState
        @Environment(MediaSession.self) private var session
        @ViewContextContains(.isInMenu) private var isInMenu

        var body: some View {
            let info = HDRReadout(session: session)
            Button {
                viewState.presentGuestSupplement(HDRPanel())
            } label: {
                Label("HDR · \(info.summary)", systemImage: info.suspicious ? "exclamationmark.triangle" : "circle.lefthalf.filled")
                if isInMenu { Text(info.sourceText) }
            }
        }
    }
}

private struct HDRPanel: VideoPlayerSupplement {
    let id = "Playback-HDR"
    let displayText = Text(verbatim: "HDR")
    let presentationStyle: VideoPlayerSupplementPresentationStyle = .expanded

    var body: some View { HDRPanelContent() }
}

private struct HDRPanelContent: View {
    @Environment(MediaSession.self) private var session
    @Environment(VideoPlayer.ViewState.self) private var viewState
    @Default(.VideoPlayer.hdrMode) private var savedMode
    @State private var proposed: HDRPlaybackMode?
    private var selection: HDRPlaybackMode { proposed ?? savedMode }

    var body: some View {
        let info = HDRReadout(session: session)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.hdrStatus).font(.headline)
                LabeledContent(L10n.hdrSourceTag, value: info.sourceText)
                if info.suspicious {
                    Label(L10n.hdrMetadataWarning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if let engine = info.engine {
                    LabeledContent(L10n.hdrSignal, value: info.signal)
                    LabeledContent(L10n.hdrTarget, value: info.target ?? L10n.unknown)
                    LabeledContent(L10n.hdrScreen, value: info.screen ?? L10n.hdrUnconfirmed)
                    if info.screen == nil { Text(L10n.hdrNoEvidence).foregroundStyle(.secondary) }
                    if let reason = info.fallback { Text(reason).foregroundStyle(.orange) }
                    if engine.player.dolbyVisionStatus.nativeValidation == .rejected {
                        Text(L10n.hdrRejected).foregroundStyle(.orange)
                    } else if engine.player.dolbyVisionStatus.nativeValidation == .validated {
                        Text(L10n.hdrNativeValidated)
                    }
                    Divider()
                    modeControls(engine)
                } else {
                    LabeledContent(L10n.hdrScreen, value: L10n.hdrUnconfirmed)
                    Text(L10n.hdrAutomaticSystem).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .frame(maxWidth: 660, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func modeControls(_ engine: MPVMediaPlayer) -> some View {
        LabeledContent(L10n.hdrModeNow, value: engine.activeHDRMode.localizedName)
        if savedMode != engine.activeHDRMode {
            LabeledContent(L10n.hdrNext, value: savedMode.localizedName)
            Text(L10n.hdrPendingInfo).foregroundStyle(.secondary)
        }
        Menu {
            HDRModeChoices(selection: Binding(get: { selection }, set: { proposed = $0 }))
        } label: {
            HStack {
                Text(L10n.hdrChoose)
                Spacer()
                Text(selection.localizedName)
                Image(systemName: "chevron.up.chevron.down")
            }
        }
        if selection == .always { Text(L10n.hdrAlwaysHint).foregroundStyle(.secondary) }
        if selection != engine.activeHDRMode {
            Button(L10n.hdrApplyResume) {
                guard session.canChangeHDRNow else { return }
                viewState.selectedSupplementID = nil
                session.applyHDRMode(selection)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!session.canChangeHDRNow)
            if !session.canChangeHDRNow { Text(L10n.hdrApplyUnavailable).foregroundStyle(.secondary) }
        }
        if selection != savedMode {
            Button(L10n.hdrLater) {
                savedMode = selection
                viewState.selectedSupplementID = nil
            }
            .buttonStyle(.bordered)
        }
    }
}
