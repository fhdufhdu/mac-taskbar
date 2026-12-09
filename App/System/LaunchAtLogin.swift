import OSLog
import ServiceManagement

/// 로그인 시 앱을 실행하도록 등록하거나 해제한다.
enum LaunchAtLogin {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "app")

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 로그인 시 실행을 켜거나 끕니다. 실패하면 false를 돌려줍니다.
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            return true
        } catch {
            logger.error("launch-at-login change failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
