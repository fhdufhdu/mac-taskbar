import OSLog
import ServiceManagement

/// 로그인 시 앱을 실행하도록 등록하거나 해제한다.
enum LaunchAtLogin {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "app")

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 등록 상태를 뒤집습니다. 실패하면 false를 돌려줍니다.
    @discardableResult
    static func toggle() -> Bool {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
            return true
        } catch {
            logger.error("launch-at-login toggle failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
