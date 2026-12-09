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

    /// `force`가 true면 앱의 응답과 무관하게 즉시 끝냅니다.
    static func quit(pid: Int32, force: Bool) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if force { app.forceTerminate() } else { app.terminate() }
    }

    /// Finder에서 휴지통 폴더를 엽니다.
    static func openTrash() {
        NSWorkspace.shared.open(URL.homeDirectory.appending(path: ".Trash"))
    }

    /// Finder에게 휴지통을 비우게 합니다. Finder를 제어할 자동화 권한이 필요합니다.
    static func emptyTrash() {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", "tell application \"Finder\" to empty trash"]
        let errors = Pipe()
        process.standardError = errors
        process.terminationHandler = { finished in
            guard finished.terminationStatus != 0 else { return }
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            logger.error("empty trash failed: \(message, privacy: .public)")
        }
        do {
            try process.run()
        } catch {
            logger.error("empty trash failed: \(error.localizedDescription, privacy: .public)")
        }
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
