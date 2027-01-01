import Foundation
import Synchronization

private final class PreferenceObservation: Sendable {
    let token = Mutex<(any NSObjectProtocol)?>(nil)
}

/// Registers before reading the initial snapshot so changes during startup are observed.
@MainActor
func preferenceUpdates<Value: Sendable>(
    named name: Notification.Name,
    center: NotificationCenter = .default,
    read: @escaping @MainActor @Sendable () -> Value
) -> AsyncStream<Value> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let observation = PreferenceObservation()
        observation.token.withLock { token in
            token = center.addObserver(forName: name, object: nil, queue: nil) { _ in
                Task { @MainActor in
                    guard observation.token.withLock({ $0 != nil }) else { return }
                    continuation.yield(read())
                }
            }
        }
        continuation.onTermination = { _ in
            observation.token.withLock { token in
                if let token {
                    center.removeObserver(token)
                }
                token = nil
            }
        }
        continuation.yield(read())
    }
}
