import MediaPlayer
import SwiftUI

@MainActor
@Observable
final class PlayerLevelFeedback {
    var value: CGFloat = 0
    var symbol = ""
    var left = true
    var visible = false
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    // Keep the system volume control in the player's window for the whole session.
    let volume = MPVolumeView(frame: CGRect(x: -240, y: 0, width: 200, height: 32))

    func show(_ level: CGFloat, symbol: String, left: Bool) {
        dismissal?.cancel()
        dismissal = nil
        self.left = left
        self.symbol = symbol
        value = level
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

    var body: some View {
        GeometryReader { proxy in
            if feedback.visible {
                let height = min(112.0, max(44.0, proxy.size.height * 0.25))
                VStack(spacing: 9) {
                    Image(systemName: feedback.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .frame(height: 20)
                    Capsule()
                        .fill(.white.opacity(0.24))
                        .frame(width: 6, height: height)
                        .overlay(alignment: .bottom) {
                            Capsule().fill(.white).frame(height: height * feedback.value)
                        }
                    Text(feedback.value, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(.white)
                .frame(width: 48)
                .padding(.vertical, 14)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .position(
                    x: feedback.left ? proxy.safeAreaInsets.leading + 40 : proxy.size.width - proxy.safeAreaInsets.trailing - 40,
                    y: proxy.size.height / 2
                )
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: feedback.visible ? 0 : 0.18), value: feedback.visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
