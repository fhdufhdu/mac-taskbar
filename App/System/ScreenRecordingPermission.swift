import AppKit
import CoreGraphics

/// 화면 기록 권한 상태를 확인하고 요청하며 시스템 설정의 해당 항목을 연다.
enum ScreenRecordingPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// 시스템 권한 요청 창을 띄웁니다.
    static func request() {
        _ = CGRequestScreenCaptureAccess()
    }

    private static let requestedKey = "screenRecordingRequested"

    /// 처음 열 때 한 번만 권한을 요청해 목록에 Taskbar가 나타나게 한 뒤, 시스템 설정의 화면 기록 항목을 엽니다.
    static func openSettings() {
        if !isGranted, !UserDefaults.standard.bool(forKey: requestedKey) {
            UserDefaults.standard.set(true, forKey: requestedKey)
            request()
        }
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }
}
