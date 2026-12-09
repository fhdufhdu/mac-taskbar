import AppKit
import CoreGraphics

/// 화면 기록 권한 상태를 확인하고 요청하며 시스템 설정의 해당 항목을 연다.
enum ScreenRecordingPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// 시스템 권한 요청 창을 띄웁니다.
    static func request() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }
}
