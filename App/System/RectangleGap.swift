import AppKit

/// Rectangle(com.knollsoft.Rectangle)의 아래쪽 화면 간격 설정을 읽고 씁니다.
/// Rectangle은 이 값을 실행할 때만 읽으므로, 값을 바꾸면 실행 중인 Rectangle을 다시 실행합니다.
@MainActor
enum RectangleGap {
    private static let bundleID = "com.knollsoft.Rectangle"
    private static let key = "screenEdgeGapBottom"

    /// 간격을 `gap`으로 맞춥니다. nil이면 설정을 지워 Rectangle 기본값(0)으로 돌립니다. 이미 같은 값이면 아무것도 하지 않습니다.
    static func apply(_ gap: CGFloat?) {
        let current = (CFPreferencesCopyAppValue(key as CFString, bundleID as CFString) as? NSNumber)?.doubleValue
        let next = gap.map(Double.init)
        guard current != next else { return }
        CFPreferencesSetAppValue(key as CFString, next.map { NSNumber(value: $0) }, bundleID as CFString)
        CFPreferencesAppSynchronize(bundleID as CFString)
        relaunchIfRunning()
    }

    /// 실행 중인 Rectangle을 종료하고, 끝나면 앞으로 가져오지 않고 다시 실행합니다. 5초 안에 끝나지 않으면 그대로 둡니다.
    private static func relaunchIfRunning() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              let url = app.bundleURL else { return }
        app.terminate()
        Task { @MainActor in
            for _ in 0..<50 where !app.isTerminated {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard app.isTerminated else { return }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        }
    }
}
