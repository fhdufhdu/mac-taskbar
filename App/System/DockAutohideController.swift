import Foundation
import OSLog
import TaskbarCore

/// 진짜 독을 화면 아래에 작게(아이콘 16pt) 두어 작업표시줄 뒤에 가리고, 원래 값으로 되돌린다.
@MainActor
final class DockAutohideController {
    private nonisolated static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "dock")
    private nonisolated static let dockDomain = "com.apple.dock"
    private static let originalKey = "dockOriginal"
    private nonisolated static let killallWaitSeconds = 2.0

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 독을 숨깁니다. 이미 숨긴 상태면 아무것도 쓰지 않고 독도 다시 시작하지 않습니다.
    func apply() {
        let current = Self.readDockPrefs()
        if DockAutohide.shouldSaveOriginal(current: current, saved: savedOriginal) {
            saveOriginal(current)
        }
        guard !DockAutohide.isApplied(current) else { return }
        Self.writeDockPrefs(DockAutohide.hiddenValues(original: savedOriginal ?? current))
        restartDock(wait: false)
    }

    /// 저장해 둔 원래 값으로 되돌립니다. 저장된 값이 없으면 아무것도 하지 않습니다.
    /// `waitForDock`이 true이면 독 재시작이 끝날 때까지 기다립니다(앱 종료 때 사용).
    func restore(waitForDock: Bool = false) {
        guard let original = savedOriginal else { return }
        Self.writeDockPrefs(original)
        restartDock(wait: waitForDock)
        defaults.removeObject(forKey: Self.originalKey)
    }

    /// "독 복원" 버튼용입니다. 저장된 원래 값이 있으면 그 값으로 되돌리고, 없는데 독 설정이 숨김 값 그대로이면 키를 지워 기본 상태로 돌립니다.
    func emergencyRestore() {
        if savedOriginal != nil {
            restore()
        } else if DockAutohide.shouldClearHiddenValues(current: Self.readDockPrefs(), saved: nil) {
            Self.writeDockPrefs(DockPrefsSnapshot(autohide: nil, autohideDelay: nil))
            restartDock(wait: false)
        }
    }

    private var savedOriginal: DockPrefsSnapshot? {
        defaults.data(forKey: Self.originalKey)
            .flatMap { try? JSONDecoder().decode(DockPrefsSnapshot.self, from: $0) }
    }

    private func saveOriginal(_ snapshot: DockPrefsSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.originalKey)
    }

    private nonisolated static func readDockPrefs() -> DockPrefsSnapshot {
        let autohide = CFPreferencesCopyAppValue("autohide" as CFString, dockDomain as CFString) as? NSNumber
        let delay = CFPreferencesCopyAppValue("autohide-delay" as CFString, dockDomain as CFString) as? NSNumber
        let tileSize = CFPreferencesCopyAppValue("tilesize" as CFString, dockDomain as CFString) as? NSNumber
        let orientation = CFPreferencesCopyAppValue("orientation" as CFString, dockDomain as CFString) as? String
        return DockPrefsSnapshot(
            autohide: autohide?.boolValue, autohideDelay: delay?.doubleValue,
            tileSize: tileSize?.doubleValue, orientation: orientation)
    }

    private nonisolated static func writeDockPrefs(_ values: DockPrefsSnapshot) {
        CFPreferencesSetAppValue("autohide" as CFString, values.autohide.map { $0 as NSNumber }, dockDomain as CFString)
        CFPreferencesSetAppValue("autohide-delay" as CFString, values.autohideDelay.map { $0 as NSNumber }, dockDomain as CFString)
        CFPreferencesSetAppValue("tilesize" as CFString, values.tileSize.map { $0 as NSNumber }, dockDomain as CFString)
        CFPreferencesSetAppValue("orientation" as CFString, values.orientation as CFString?, dockDomain as CFString)
        CFPreferencesAppSynchronize(dockDomain as CFString)
    }

    private func restartDock(wait: Bool) {
        if wait {
            Self.runKillall()
        } else {
            DispatchQueue.global(qos: .utility).async { Self.runKillall() }
        }
    }

    private nonisolated static func runKillall() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            logger.error("killall Dock failed to start: \(error.localizedDescription, privacy: .public)")
            return
        }
        if finished.wait(timeout: .now() + killallWaitSeconds) == .timedOut {
            logger.error("killall Dock did not finish in time")
            return
        }
        if process.terminationStatus != 0 {
            logger.error("killall Dock exited with status \(process.terminationStatus)")
        }
    }
}
