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
    private var hotKeyMonitors: [Any] = []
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
        installKeyboardEntry()
    }

    // MARK: 키보드로 쓰기

    private static let keyT: UInt16 = 17
    private static let keyF10: UInt16 = 109
    private static let keyContextMenu: UInt16 = 110

    /// ⌃⌥T로 작업표시줄에 키보드 포커스를 줍니다. 다른 앱이 앞일 때는 전역 모니터(손쉬운 사용 권한 필요), 이 앱이 키 창일 때는 지역 모니터가 받습니다.
    private func installKeyboardEntry() {
        let isEntry: (NSEvent) -> Bool = { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
            return event.keyCode == Self.keyT && flags == [.control, .option]
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard isEntry(event) else { return }
            MainActor.assumeIsolated { self?.enterKeyboardMode() }
        }) { hotKeyMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard isEntry(event) else { return event }
            MainActor.assumeIsolated { self?.enterKeyboardMode() }
            return nil
        }) { hotKeyMonitors.append(local) }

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

    /// 키보드 조작을 끝냅니다. `restoreApp`이면 들어오기 전에 맨 앞이던 앱으로 포커스를 돌려줍니다.
    func leaveKeyboardMode(restoreApp: Bool) {
        guard let id = keyboardScreen else { return }
        keyboardScreen = nil
        models[id]?.leaveKeyboard()
        if let panel = panels[id] as? TaskbarPanel {
            panel.acceptsKey = false
            panel.keyHandler = nil
            panel.resignKey()
        }
        if restoreApp { previousApp?.activate() }
        previousApp = nil
    }

    /// 키 입력을 처리하면 true입니다. 명령 키 조합만 지나가게 두고 나머지는 모두 삼킵니다.
    private func handleKey(_ event: NSEvent, model: ScreenModel) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { return false }
        let option = flags.contains(.option)
        switch event.keyCode {
        case 123: option ? model.moveFocusedPin(by: -1, store: store) : model.moveFocus(by: -1, store: store)
        case 124: option ? model.moveFocusedPin(by: 1, store: store) : model.moveFocus(by: 1, store: store)
        case 126: model.openPreviewForFocused(store: store)
        case 36, 76, 49: model.activateFocused(store: store)
        case Self.keyContextMenu: model.openContextMenuForFocused(store: store)
        case Self.keyF10 where flags.contains(.shift): model.openContextMenuForFocused(store: store)
        case 53:
            if FlyoutController.shared.hasOpenFlyoutBesidesTooltip {
                FlyoutController.shared.close()
            } else {
                leaveKeyboardMode(restoreApp: true)
            }
        case 48: leaveKeyboardMode(restoreApp: true)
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
