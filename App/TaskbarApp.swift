import AppKit
import ApplicationServices
import Observation
import OSLog
import TaskbarCore

/// 손쉬운 사용 권한 상태를 확인하고 요청한다.
enum AccessibilityPermission {
    static var isGranted: Bool {
        AXIsProcessTrusted()
    }

    static func request() {
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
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
    private lazy var catController = CatOverlayController(store: taskbarStore)
    private let dockController = DockAutohideController()
    private var termSource: DispatchSourceSignal?
    private var reservations: [CGDirectDisplayID: CGFloat] = [:]
    /// 이 실행에서 Rectangle 간격을 맞췄는지 여부입니다.
    private var managesRectangleGap = false
    private lazy var windowAvoider = WindowAvoider(reservedScreens: { [weak self] in
        self?.reservedScreens() ?? []
    })
    private lazy var settingsWindow = SettingsWindowController(store: store) { [weak self] in
        guard let self else { return }
        store.settings.hideDock = false
        dockController.emergencyRestore()
    }
    private let settingsItem = NSMenuItem(title: "설정…", action: #selector(openSettings), keyEquivalent: ",")
    private let accessibilityItem = NSMenuItem(
        title: "손쉬운 사용 권한 열기", action: #selector(openAccessibilitySettings), keyEquivalent: "")
    private let screenRecordingItem = NSMenuItem(
        title: "화면 기록 권한 열기", action: #selector(openScreenRecordingSettings), keyEquivalent: "")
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
        for entry in [settingsItem, accessibilityItem, screenRecordingItem, loginItem] { entry.target = self }
        menu.addItem(settingsItem)
        menu.addItem(accessibilityItem)
        menu.addItem(screenRecordingItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        if !AccessibilityPermission.isGranted {
            AccessibilityPermission.request()
        }
        taskbarStore.start()
        panelController.onReservationChange = { [weak self] heights in
            self?.reservations = heights
            self?.windowAvoider.reevaluateAll()
            self?.applyRectangleGap()
        }
        panelController.onScreens = { [weak self] screens in
            self?.catController.attach(screens: screens)
        }
        panelController.start()
        windowAvoider.start()
        trackHideDock()
        trackAppearance()
        trackHoverKeys()
        trackRectangleGap()
        FlyoutController.shared.previewCloseDelay = { [store] in Double(store.settings.previewCloseDelayMs) / 1000 }
        installTerminationSignalHandler()
        Self.logger.info("launch finished, status item installed")
    }

    /// 독 숨기기 설정이 바뀔 때마다 독을 숨기거나 되돌립니다. 처음 호출할 때도 현재 설정을 반영합니다.
    private func trackHideDock() {
        let hide = withObservationTracking {
            store.settings.hideDock
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackHideDock() }
        }
        if hide { dockController.apply() } else { dockController.restore() }
    }

    /// 모양·배경 재질 설정이 바뀔 때마다 앱 외형에 반영합니다. 처음 호출할 때도 현재 설정을 반영합니다.
    private func trackAppearance() {
        let settings = withObservationTracking {
            store.settings
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackAppearance() }
        }
        Theme.apply(settings.appearance)
        Theme.surfaceSettings = settings
    }

    /// 호버 단축키 설정이 바뀔 때마다 키 입력 탭에 반영합니다. 처음 호출할 때도 현재 설정을 반영합니다.
    private func trackHoverKeys() {
        let enabled = withObservationTracking {
            store.settings.hoverKeysEnabled
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackHoverKeys() }
        }
        HoverKeyTap.shared.isAllowed = enabled
    }

    /// Rectangle 간격 설정이 바뀔 때마다 Rectangle에 반영합니다. 처음 호출할 때도 현재 설정을 반영합니다.
    private func trackRectangleGap() {
        _ = withObservationTracking {
            store.settings.rectangleGap
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackRectangleGap() }
        }
        applyRectangleGap()
    }

    /// 가장 높은 작업표시줄의 높이입니다.
    private var tallestReservation: CGFloat? { reservations.values.max() }

    /// 켜져 있으면 Rectangle 아래쪽 간격을 가장 높은 작업표시줄 높이로 맞춥니다.
    /// 꺼져 있으면 이 앱이 맞춰 둔 간격만 지우고, 사용자가 직접 넣은 값은 그대로 둡니다.
    private func applyRectangleGap() {
        if store.settings.rectangleGap {
            guard let height = tallestReservation else { return }
            RectangleGap.apply(height)
            managesRectangleGap = true
        } else if managesRectangleGap {
            RectangleGap.apply(nil)
            managesRectangleGap = false
        }
    }

    /// SIGTERM을 일반 종료 경로로 보내 독을 되돌린 뒤 끝냅니다.
    private func installTerminationSignalHandler() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        termSource = source
    }

    func applicationWillTerminate(_ notification: Notification) {
        HoverKeyTap.shared.clear()
        if store.settings.hideDock { dockController.restore(waitForDock: true) }
    }

    /// 작업표시줄 패널이 있는 화면마다 지금의 프레임과 사용 가능 영역에 막대 높이를 더해 돌려줍니다.
    private func reservedScreens() -> [ReservedScreen] {
        let stackedGap = store.settings.rectangleGap ? tallestReservation.map(Double.init) : nil
        return NSScreen.screens.compactMap { screen in
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
                  let thickness = reservations[id] else { return nil }
            return ReservedScreen(id: id, frame: screen.frame, visibleFrame: screen.visibleFrame, thickness: thickness, stackedGap: stackedGap)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        accessibilityItem.isHidden = AccessibilityPermission.isGranted
        screenRecordingItem.isHidden = ScreenRecordingPermission.isGranted
        loginItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    /// 메뉴가 닫힌 다음 실행 루프에서 설정 창을 엽니다. 메뉴 추적 중에는 앱 활성화가 무시될 수 있습니다.
    @objc private func openSettings() {
        DispatchQueue.main.async { [weak self] in self?.settingsWindow.show() }
    }

    @objc private func openAccessibilitySettings() {
        AccessibilityPermission.openSettings()
    }

    @objc private func openScreenRecordingSettings() {
        ScreenRecordingPermission.openSettings()
    }

    @objc private func toggleLaunchAtLogin() {
        if !LaunchAtLogin.set(!LaunchAtLogin.isEnabled) { NSSound.beep() }
    }
}
