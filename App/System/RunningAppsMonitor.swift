import AppKit
import TaskbarCore

@MainActor
final class RunningAppsMonitor {
    private static let notifications: [Notification.Name] = [
        NSWorkspace.didLaunchApplicationNotification,
        NSWorkspace.didTerminateApplicationNotification,
        NSWorkspace.didActivateApplicationNotification,
        NSWorkspace.didHideApplicationNotification,
        NSWorkspace.didUnhideApplicationNotification,
    ]

    private(set) var apps: [RunningApp] = []
    private var observers: [any NSObjectProtocol] = []

    func start(onChange: @escaping @MainActor ([RunningApp]) -> Void) {
        stop()
        apps = Self.snapshot()
        onChange(apps)

        let center = NSWorkspace.shared.notificationCenter
        observers = Self.notifications.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let updated = Self.snapshot()
                    guard updated != self.apps else { return }
                    self.apps = updated
                    onChange(updated)
                }
            }
        }
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach(center.removeObserver)
        observers = []
    }

    private static func snapshot() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .sorted { lhs, rhs in
                switch (lhs.launchDate, rhs.launchDate) {
                case let (l?, r?): l < r
                case (_?, nil): true
                default: false
                }
            }
            .map {
                RunningApp(
                    pid: $0.processIdentifier,
                    bundleIdentifier: $0.bundleIdentifier,
                    bundleURL: $0.bundleURL,
                    name: $0.localizedName ?? $0.bundleIdentifier ?? "",
                    isActive: $0.isActive,
                    isHidden: $0.isHidden
                )
            }
    }
}
