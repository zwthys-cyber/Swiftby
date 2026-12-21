import MediaPlayer
import SwiftUI

@MainActor
@Observable
final class PlayerLevelFeedback {
    var value: CGFloat = 0
    enum Kind { case brightness, volume, unavailable }
    var kind: Kind = .brightness
    var visible = false
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    // Keep the system volume control in the player's window for the whole session.
    let volume = MPVolumeView(frame: CGRect(x: -240, y: 0, width: 200, height: 32))

    func show(_ level: CGFloat, kind: Kind) {
        dismissal?.cancel()
        dismissal = nil
        self.kind = kind
        value = min(1, max(0, level))
        visible = true
    }

    func finish() {
        guard visible else { return }
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.visible = false
        }
    }

    func reset() {
        dismissal?.cancel()
        visible = false
    }
}

struct PlayerLevelOverlay: View {
    let feedback: PlayerLevelFeedback

    @Environment(VideoPlayer.ViewState.self) private var controls

    private var speaker: String {
        if feedback.kind == .unavailable { return "speaker.slash" }
        switch feedback.value {
        case 0: return "speaker.slash.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    private var percentage: some View {
        Text(feedback.value, format: .percent.precision(.fractionLength(0)))
            .font(.system(size: 14, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: 43)
    }

    private var volumeBar: some View {
        HStack(spacing: 8) {
            percentage
            GeometryReader { proxy in
                let x = PlayerPanPolicy.volumeThumbOffset(level: feedback.value, width: proxy.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(.white).frame(width: x + 4.5)
                    Circle().fill(.white).frame(width: 9, height: 9).offset(x: x)
                }
                .frame(height: 5)
            }
            .frame(height: 5)
            Image(systemName: speaker)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 22)
        }
        .padding(.horizontal, 9)
        .frame(width: 190, height: 36)
    }

    private var brightnessBadge: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max")
                .font(.system(size: 23, weight: .medium))
            percentage
        }
        .frame(width: 114, height: 43)
    }

    @ViewBuilder private var badge: some View {
        let content = Group {
            if feedback.kind == .brightness { brightnessBadge } else { volumeBar }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.32), lineWidth: 0.8))
        }
    }

    var body: some View {
        GeometryReader { proxy in
            if feedback.visible {
                let safe = controls.systemInsets
                let isVolume = feedback.kind != .brightness
                let trailing = max(16, safe.trailing, proxy.safeAreaInsets.trailing)
                let top = max(16, safe.top, proxy.safeAreaInsets.top)
                let toolbar = controls.visibleElements.contains(.toolbar)
                badge
                    .environment(\.colorScheme, .dark)
                    .environment(\.layoutDirection, .leftToRight)
                    .position(
                        x: isVolume ? max(proxy.size.width / 2, proxy.size.width - trailing - 103) : proxy.size.width / 2,
                        y: top + (toolbar ? 72 : 26)
                    )
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: feedback.visible ? 0 : 0.18), value: feedback.visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
