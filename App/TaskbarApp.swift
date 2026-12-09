import AppKit
import ApplicationServices
import OSLog
import ServiceManagement

/// 손쉬운 사용 권한 상태를 확인하고 요청한다.
enum AccessibilityPermission {
    static var isGranted: Bool {
        AXIsProcessTrusted()
    }

    static func request() {
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

@main
@MainActor
final class TaskbarApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "app")
    private var statusItem: NSStatusItem?
    private let store = SettingsStore()
    private lazy var taskbarStore = TaskbarStore(settings: store)
    private lazy var panelController = TaskbarPanelController(store: taskbarStore)
    private let settingsItem = NSMenuItem(title: "설정…", action: nil, keyEquivalent: ",")
    private let accessibilityItem = NSMenuItem(
        title: "손쉬운 사용 권한 열기", action: #selector(openAccessibilitySettings), keyEquivalent: "")
    private let loginItem = NSMenuItem(
        title: "로그인 시 실행", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    static func main() {
        let app = NSApplication.shared
        let delegate = TaskbarApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let description = "Taskbar 메뉴"
            button.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: description)
            button.setAccessibilityLabel(description)
        }

        let menu = NSMenu()
        menu.delegate = self
        for entry in [accessibilityItem, loginItem] { entry.target = self }
        menu.addItem(settingsItem)
        menu.addItem(accessibilityItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        if !AccessibilityPermission.isGranted {
            AccessibilityPermission.request()
        }
        taskbarStore.start()
        panelController.start()
        Self.logger.info("launch finished, status item installed")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        accessibilityItem.isHidden = AccessibilityPermission.isGranted
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            Self.logger.error("launch-at-login toggle failed: \(error.localizedDescription, privacy: .public)")
            NSSound.beep()
        }
    }
}
