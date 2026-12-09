import AppKit
import OSLog

/// 작업표시줄 버튼이 앱과 창에 하는 일입니다. 손쉬운 사용 호출은 메인 액터 밖에서 합니다.
@MainActor
enum AppActions {
    private nonisolated static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "actions")

    /// 번들 ID로 앱을 찾아 실행합니다.
    static func launch(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            logger.error("launch: no app for \(bundleID, privacy: .public)")
            return
        }
        open(at: url)
    }

    /// 숨김을 풀고 앞으로 가져옵니다.
    static func unhide(pids: [Int32]) {
        for app in pids.compactMap({ NSRunningApplication(processIdentifier: $0) }) {
            app.unhide()
            app.activate()
        }
    }

    /// 창이 없는 실행 중 앱을 활성화하고 reopen을 보냅니다(독과 같음). Finder는 새 창을, 다른 앱은 기본 창을 엽니다.
    static func reopen(pid: Int32) {
        showMainWindow(pid: pid, hasWindows: false)
    }

    /// 앱을 활성화한 뒤 메뉴 항목에 `AXPress`를 보냅니다. 키 입력을 흉내 내지 않습니다.
    static func press(_ menuItem: AXElement, pid: Int32) {
        Task.detached {
            await activate(pid: pid)
            do {
                try menuItem.perform(kAXPressAction)
            } catch {
                logger.error("press menu item failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// 앱을 앞으로 가져옵니다. 창이 없으면 앱이 기본 창을 열 수 있게 앱 파일을 다시 엽니다.
    static func showMainWindow(pid: Int32, hasWindows: Bool) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if app.isHidden { app.unhide() }
        app.activate()
        if !hasWindows, let url = app.bundleURL { open(at: url) }
    }

    /// 창을 앞으로 가져오고 그 앱을 활성화합니다.
    static func raise(_ window: WindowInfo) {
        focus(window, unminimize: false)
    }

    static func minimize(_ window: WindowInfo) {
        Task.detached {
            try? window.element.setAttribute(kAXMinimizedAttribute, kCFBooleanTrue)
        }
    }

    /// 최소화를 풀고 창을 앞으로 가져옵니다.
    static func restore(_ window: WindowInfo) {
        focus(window, unminimize: true)
    }

    private static func focus(_ window: WindowInfo, unminimize: Bool) {
        Task.detached {
            if unminimize { try? window.element.setAttribute(kAXMinimizedAttribute, kCFBooleanFalse) }
            try? window.element.setAttribute(kAXMainAttribute, kCFBooleanTrue)
            try? window.element.perform(kAXRaiseAction)
            await activate(pid: window.pid)
        }
    }

    /// 앱의 모든 창을 최소화에서 풀고 앞으로 가져옵니다.
    static func showAllWindows(_ windows: [WindowInfo], pids: [Int32]) {
        Task.detached {
            for window in windows {
                try? window.element.setAttribute(kAXMinimizedAttribute, kCFBooleanFalse)
                try? window.element.perform(kAXRaiseAction)
            }
            for pid in pids { await activate(pid: pid) }
        }
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func hide(pid: Int32) {
        NSRunningApplication(processIdentifier: pid)?.hide()
    }

    /// `force`가 true면 앱의 응답과 무관하게 즉시 끝냅니다. 앱이 끝날 때까지 버튼은 종료 중으로 흐리게 보입니다.
    static func quit(pid: Int32, force: Bool) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        QuittingApps.shared.mark(pid)
        if force { app.forceTerminate() } else { app.terminate() }
    }

    private static func activate(pid: Int32) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if app.isHidden { app.unhide() }
        app.activate()
    }

    private static func open(at url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error { logger.error("open app failed: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
