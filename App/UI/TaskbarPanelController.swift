import AppKit
import Observation
import OSLog
import SwiftUI
import TaskbarCore

/// 키보드로 작업표시줄을 쓰는 동안(`acceptsKey`)에만 키 창이 되는 작업표시줄 패널입니다.
/// 키 창일 때 받은 키 입력은 `keyHandler`가 먼저 처리합니다.
final class TaskbarPanel: NSPanel {
    var acceptsKey = false
    var keyHandler: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { acceptsKey }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, isKeyWindow, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

private final class TaskbarHostingView: NSHostingView<TaskbarView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 모니터마다 화면 아래쪽에 작업표시줄 패널을 하나씩 만들고, 화면 구성이 바뀌면 따라갑니다.
@MainActor
final class TaskbarPanelController {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "panels")

    private let store: TaskbarStore
    private var models: [CGDirectDisplayID: ScreenModel] = [:]
    /// 화면별 직전 크기 등급입니다. 관찰 대상이 아니므로 `refresh()`가 스스로를 다시 부르지 않습니다.
    private var sizeClasses: [CGDirectDisplayID: SizeClass] = [:]
    private var reservations: [CGDirectDisplayID: CGFloat] = [:]
    private var screenObserver: (any NSObjectProtocol)?
    private var resignObserver: (any NSObjectProtocol)?
    /// 키보드로 쓰는 중인 화면입니다. 쓰지 않으면 nil입니다.
    private var keyboardScreen: CGDirectDisplayID?
    /// 키보드로 들어오기 전에 맨 앞이던 앱입니다. 나갈 때 포커스를 돌려줍니다.
    private var previousApp: NSRunningApplication?

    private(set) var panels: [CGDirectDisplayID: NSPanel] = [:]
    /// 화면별 막대 높이가 바뀔 때마다 부릅니다.
    var onReservationChange: (([CGDirectDisplayID: CGFloat]) -> Void)?

    init(store: TaskbarStore) {
        self.store = store
    }

    func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncPanels()
                self?.refresh()
            }
        }
        syncPanels()
        track()
        installKeyboardObservers()
    }

    // MARK: 키보드로 쓰기

    private enum KeyCode {
        static let returnKey: UInt16 = 36
        static let keypadEnter: UInt16 = 76
        static let space: UInt16 = 49
        static let tab: UInt16 = 48
        static let escape: UInt16 = 53
        static let leftArrow: UInt16 = 123
        static let rightArrow: UInt16 = 124
        static let upArrow: UInt16 = 126
        static let f10: UInt16 = 109
        static let contextMenu: UInt16 = 110
    }

    /// 키보드 조작 중 플라이아웃이 닫히거나 키 창이 바뀌는 것을 지켜봅니다.
    private func installKeyboardObservers() {
        FlyoutController.shared.onClose = { [weak self] in self?.reclaimKey() }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard note.object is TaskbarPanel else { return }
            Task { @MainActor in self?.keyWindowDidChange() }
        }
    }

    /// 마우스 포인터가 있는 화면(없으면 주 화면)의 작업표시줄에 키보드 포커스를 줍니다.
    func enterKeyboardMode() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let screen, let id = displayID(of: screen), let panel = panels[id] as? TaskbarPanel, let model = models[id] else { return }
        if let active = keyboardScreen, active != id { leaveKeyboardMode(restoreApp: false) }
        if keyboardScreen == nil {
            let front = NSWorkspace.shared.frontmostApplication
            previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        }
        keyboardScreen = id
        panel.keyHandler = { [weak self, weak model] event in
            guard let self, let model else { return false }
            return handleKey(event, model: model)
        }
        panel.acceptsKey = true
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        model.enterKeyboard(store: store)
    }

    /// 키보드 조작을 끝냅니다. `restoreApp`이면 들어오기 전에 맨 앞이던 앱으로 포커스를 돌려주고, 그 앱이 없으면 이 앱을 비활성화합니다.
    /// 끝난 뒤에도 패널이 키 창이면 키를 내려놓습니다.
    func leaveKeyboardMode(restoreApp: Bool) {
        guard let id = keyboardScreen else { return }
        keyboardScreen = nil
        models[id]?.leaveKeyboard()
        let panel = panels[id] as? TaskbarPanel
        panel?.acceptsKey = false
        panel?.keyHandler = nil
        if restoreApp, let previousApp {
            previousApp.activate()
        } else if NSApp.isActive {
            NSApp.deactivate()
        }
        previousApp = nil
        if let panel, panel.isKeyWindow { panel.resignKey() }
    }

    /// 키 입력을 처리하면 true입니다. 명령 키 조합만 지나가게 두고 나머지는 모두 삼킵니다.
    private func handleKey(_ event: NSEvent, model: ScreenModel) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { return false }
        let option = flags.contains(.option)
        switch event.keyCode {
        case KeyCode.leftArrow: option ? model.moveFocusedPin(by: -1, store: store) : model.moveFocus(by: -1, store: store)
        case KeyCode.rightArrow: option ? model.moveFocusedPin(by: 1, store: store) : model.moveFocus(by: 1, store: store)
        case KeyCode.upArrow: model.openPreviewForFocused(store: store)
        case KeyCode.returnKey, KeyCode.keypadEnter, KeyCode.space:
            if !event.isARepeat { model.activateFocused(store: store) }
        case KeyCode.contextMenu: model.openContextMenuForFocused(store: store)
        case KeyCode.f10 where flags.contains(.shift): model.openContextMenuForFocused(store: store)
        case KeyCode.escape:
            if FlyoutController.shared.hasOpenFlyoutBesidesTooltip {
                FlyoutController.shared.close()
            } else {
                leaveKeyboardMode(restoreApp: true)
            }
        case KeyCode.tab: leaveKeyboardMode(restoreApp: true)
        default: break
        }
        return true
    }

    /// 키보드 조작 중에 플라이아웃이 닫히면 작업표시줄이 키 포커스를 다시 받습니다.
    private func reclaimKey() {
        guard let id = keyboardScreen, let panel = panels[id] else { return }
        panel.makeKey()
    }

    /// 키 창이 이 앱의 작업표시줄이나 플라이아웃이 아니게 되면(다른 앱이 앞으로 나온 경우 등) 키보드 조작을 끝냅니다.
    private func keyWindowDidChange() {
        guard keyboardScreen != nil else { return }
        let key = NSApp.keyWindow
        if key is TaskbarPanel || key is TransientPanel { return }
        leaveKeyboardMode(restoreApp: false)
    }

    /// 화면 목록에 맞춰 패널을 만들고 지웁니다.
    private func syncPanels() {
        let screens = Dictionary(NSScreen.screens.compactMap { screen in displayID(of: screen).map { ($0, screen) } },
                                 uniquingKeysWith: { first, _ in first })
        let removed = panels.keys.filter { screens[$0] == nil }
        for id in removed {
            panels[id]?.orderOut(nil)
            panels[id]?.contentView = nil
            panels[id]?.close()
            panels[id] = nil
            sizeClasses[id] = nil
            if keyboardScreen == id { keyboardScreen = nil }
            models[id] = nil
            reservations[id] = nil
        }
        var created = 0
        for (id, screen) in screens where panels[id] == nil {
            let model = ScreenModel(displayID: id)
            models[id] = model
            panels[id] = makePanel(for: screen, model: model)
            created += 1
        }
        Self.logger.info("panels synced: created \(created), removed \(removed.count), total \(self.panels.count)")
    }

    private func makePanel(for screen: NSScreen, model: ScreenModel) -> NSPanel {
        let panel = TaskbarPanel(
            contentRect: NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                                height: DesignTokens.taskbarHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let hosting = TaskbarHostingView(rootView: TaskbarView(store: store, model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.orderFrontRegardless()
        return panel
    }

    /// `refresh()`가 읽은 관찰 값이 바뀌면 다시 계산합니다.
    private func track() {
        withObservationTracking {
            refresh()
        } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
    }

    private func refresh() {
        var heights: [CGDirectDisplayID: CGFloat] = [:]
        for screen in NSScreen.screens {
            guard let id = displayID(of: screen), let panel = panels[id], let model = models[id] else { continue }
            let items = store.items(for: screen)
            let result = TaskbarLayout.layout(LayoutInput(
                barWidth: screen.frame.width,
                labelWidths: items.map(labelWidth),
                settings: store.settings.settings,
                previousSizeClass: sizeClasses[id] ?? .regular,
                pinnedCount: items.filter(\.isPinned).count))
            sizeClasses[id] = result.sizeClass
            model.apply(items: items, layout: result)
            let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                               height: result.barHeight)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            heights[id] = result.barHeight
        }
        if heights != reservations {
            reservations = heights
            onReservationChange?(heights)
        }
    }

    /// 실행 중이 아닌 버튼은 레이블을 그리지 않으므로 nil입니다.
    private func labelWidth(for item: TaskbarItem) -> CGFloat? {
        guard item.isRunning else { return nil }
        return ceil((item.label as NSString).size(withAttributes: [.font: TaskbarMetrics.captionFont]).width)
    }

    private func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
