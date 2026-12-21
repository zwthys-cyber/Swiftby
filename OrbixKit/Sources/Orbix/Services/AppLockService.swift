import SwiftUI
import LocalAuthentication

/// 切到后台后多久锁定 Orbix 的发现/下载页；Jellyfin 首页与播放不受影响。
enum AppLockGrace: Int, CaseIterable, Identifiable {
    case immediate = 0
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .immediate: return String(localized: "立即", bundle: .module, comment: "Lock immediately")
        case .oneMinute: return String(localized: "1 分钟", bundle: .module, comment: "Lock after 1 minute")
        case .fiveMinutes: return String(localized: "5 分钟", bundle: .module, comment: "Lock after 5 minutes")
        }
    }

    /// 后台停留超过宽限才需要重新验证；立即锁定即任何后台停留都锁。
    func shouldLock(backgroundDuration: TimeInterval) -> Bool {
        backgroundDuration > TimeInterval(rawValue)
    }
}

@MainActor
final class AppLockService: ObservableObject {
    static let shared = AppLockService()

    @Published var isObscured = false
    @Published var isLocked: Bool
    @Published var isEnabled: Bool {
        didSet {
            PersistenceService.shared.appLockEnabled = isEnabled
            if !isEnabled { isLocked = false }
        }
    }

    @Published var grace: AppLockGrace {
        didSet {
            PersistenceService.shared.appLockGraceSeconds = grace.rawValue
        }
    }

    private var enteredBackgroundAt: Date?
    private var isAuthenticating = false

    var isDeviceSupported: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    var hasFaceID: Bool {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .faceID
    }

    private init() {
        let enabled = PersistenceService.shared.appLockEnabled
        isEnabled = enabled
        grace = AppLockGrace(rawValue: PersistenceService.shared.appLockGraceSeconds) ?? .oneMinute
        isLocked = enabled
        observeLifecycle()
    }

    private func observeLifecycle() {
        NotificationCenter.default.addObserver(self, selector: #selector(willResignActive),
                                              name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didBecomeActive),
                                              name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(didEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    @objc private func willResignActive() { isObscured = isEnabled }
    @objc private func didBecomeActive() { isObscured = false }

    @objc private func didEnterBackground() {
        guard isEnabled else { return }
        enteredBackgroundAt = Date()
    }

    @objc private func willEnterForeground() {
        guard isEnabled else { return }

        // 只标记锁定，不立刻弹验证：用户可能停在 Jellyfin 页，
        // 等切到发现/下载页时由 AppLockGate 触发验证。
        if let entered = enteredBackgroundAt,
           grace.shouldLock(backgroundDuration: Date().timeIntervalSince(entered)) {
            isLocked = true
        }
        enteredBackgroundAt = nil
    }

    func authenticate(reason: String = OrbixStrings.lockUnlockReason) {
        guard isEnabled else {
            isLocked = false
            return
        }
        // 发现/下载两个 Tab 各挂一个 gate，避免重复弹验证
        guard !isAuthenticating else { return }
        isAuthenticating = true

        let context = LAContext()
        context.localizedFallbackTitle = OrbixStrings.lockFallbackTitle

        Task { @MainActor in
            defer { isAuthenticating = false }
            do {
                let success = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: reason
                )
                if success {
                    isLocked = false
                }
            } catch {
                isLocked = true
            }
        }
    }

    func lock() {
        guard isEnabled else { return }
        isLocked = true
    }
}

/// 只包裹 Orbix 的发现/下载页；Jellyfin 首页与播放不经过这里，不会被锁。
struct AppLockGate<Content: View>: View {
    @EnvironmentObject private var appLock: AppLockService
    @State private var isVisible = false
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            content
            if appLock.isObscured {
                Color(.systemBackground).ignoresSafeArea().zIndex(101)
            }
            if appLock.isLocked {
                LockScreen()
                    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
                    .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: appLock.isLocked)
        .onAppear {
            isVisible = true
            if appLock.isLocked { appLock.authenticate() }
        }
        .onDisappear { isVisible = false }
        .onChange(of: appLock.isLocked) { _, locked in
            // 回前台时正停在 Orbix 页则立即验证；停在 Jellyfin 页时不打扰，
            // 切回 Orbix 页由 onAppear 触发。
            if locked && isVisible { appLock.authenticate() }
        }
    }
}

private struct LockScreen: View {
    @EnvironmentObject private var appLock: AppLockService

    private var biometricIcon: String {
        appLock.hasFaceID ? "faceid" : "touchid"
    }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 16) {
                Button {
                    appLock.authenticate()
                } label: {
                    Image(systemName: biometricIcon)
                        .font(.system(size: 40, weight: .regular))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(OrbixStrings.lockUnlockReason)

                Text(String(localized: "轻点以验证身份", bundle: .module, comment: "Tap to verify identity"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
