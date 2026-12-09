import AppKit
import TaskbarCore

/// 실행 중 앱의 창 하나입니다. 제목이 비어 있으면 앱 이름을 씁니다.
struct WindowInfo: Sendable, Identifiable {
    let id: String
    let pid: Int32
    let element: AXElement
    let title: String
    let isMinimized: Bool
    /// 앱의 주 창이면 true입니다.
    let isMain: Bool
    /// 창의 프레임(AppKit 좌표)입니다. 위치나 크기를 읽지 못하면 nil입니다.
    let frame: CGRect?
    /// 앱의 포커스 창이면 true입니다.
    let isFocused: Bool
}

/// 실행 중 앱의 창을 손쉬운 사용 알림으로 변화를 알아채 읽어 보관한다. 읽기는 메인 액터 밖에서 하며,
/// 손쉬운 사용 권한이 없으면 창이 없는 것으로 다룬다.
@MainActor
final class WindowsMonitor {
    private static let tick = Duration.seconds(1)
    private static let rescanTicks = 5
    private static let debounce = Duration.milliseconds(50)
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXUIElementDestroyedNotification,
        kAXMainWindowChangedNotification, kAXFocusedWindowChangedNotification,
    ]
    /// 창 요소가 직접 보내는 알림입니다.
    private static let windowNotifications = [
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        kAXUIElementDestroyedNotification, kAXTitleChangedNotification,
        kAXMovedNotification,
    ]

    private var apps: @MainActor () -> [RunningApp] = { [] }
    private var onMinimizedChange: @MainActor ([MinimizedWindow]) -> Void = { _ in }
    private var task: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private lazy var registry = AXAppObserverRegistry(
        notifications: WindowsMonitor.appNotifications,
        handler: { [weak self] pid, _, _ in self?.schedule(pid: pid) },
        onRegistered: { [weak self] pid, _ in self?.schedule(pid: pid) })
    private var pending: Set<Int32> = []
    private var observedWindows: [Int32: Set<String>] = [:]
    private var windowsByPid: [Int32: [WindowInfo]] = [:]
    private var minimized: [MinimizedWindow] = []
    /// 앱별 읽기 세대입니다. 읽기를 시작하거나 알림이 올 때 올라가고, 결과는 세대가 그대로일 때만 반영합니다.
    private var generations: [Int32: Int] = [:]
    private var wasGranted = false

    /// 창 목록을 다시 읽어 보관한 뒤마다 부릅니다.
    var onChange: (@MainActor () -> Void)?

    /// 앱마다 손쉬운 사용 알림을 받아 그 앱의 창만 다시 읽는다. 놓친 알림에 대비해 5초마다 전체를 다시 읽는다.
    /// 읽기는 메인 액터 밖에서 하고, 최소화한 창 목록이 바뀐 때만 `onMinimizedChange`를 부른다.
    func start(
        apps: @escaping @MainActor () -> [RunningApp],
        onChange onMinimizedChange: @escaping @MainActor ([MinimizedWindow]) -> Void
    ) {
        stop()
        self.apps = apps
        self.onMinimizedChange = onMinimizedChange
        task = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                guard let self else { return }
                let justGranted = self.syncObservers()
                if justGranted || ticks % Self.rescanTicks == 0 { await self.rescanAll() }
                ticks += 1
                try? await Task.sleep(for: Self.tick)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        debounceTask?.cancel()
        debounceTask = nil
        removeAllObservers()
    }

    /// 실행 중인 앱 목록이 바뀐 뒤 부른다. 앱에 맞춰 관찰자를 더하고 뺀다.
    func appsDidChange() {
        _ = syncObservers()
    }

    /// 관찰자를 현재 앱 목록에 맞춘다. 권한을 막 얻었으면 true를 돌려준다.
    private func syncObservers() -> Bool {
        let granted = AccessibilityPermission.isGranted
        defer { wasGranted = granted }
        guard granted else {
            removeAllObservers()
            if !windowsByPid.isEmpty || !minimized.isEmpty {
                windowsByPid = [:]
                publish()
            }
            return false
        }
        let current = apps()
        let alive = Set(current.map(\.pid))
        var removed = false
        for pid in registry.pids.union(windowsByPid.keys).subtracting(alive) {
            observedWindows[pid] = nil
            windowsByPid[pid] = nil
            generations[pid] = nil
            pending.remove(pid)
            removed = true
        }
        registry.sync(pids: alive)
        if removed { publish() }
        return !wasGranted
    }

    private func removeAllObservers() {
        registry.removeAll()
        pending = []
        observedWindows = [:]
        generations = [:]
    }

    /// 짧은 시간 안에 온 알림을 모아 한 번에 읽는다.
    private func schedule(pid: Int32) {
        pending.insert(pid)
        generations[pid, default: 0] += 1
        guard debounceTask == nil else { return }
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled, let self else { return }
            self.debounceTask = nil
            let pids = self.pending
            self.pending = []
            await self.read(pids: pids)
        }
    }

    private func read(pids: Set<Int32>) async {
        await read(apps: apps().filter { pids.contains($0.pid) })
    }

    private func rescanAll() async {
        await read(apps: apps())
    }

    /// 앱들의 창을 읽어 앱별로 합친다. 읽는 동안 그 앱의 세대가 바뀌었으면 그 앱의 결과는 버린다.
    private func read(apps targets: [RunningApp]) async {
        guard AccessibilityPermission.isGranted else { return }
        var stamps: [Int32: Int] = [:]
        for app in targets {
            let next = generations[app.pid, default: 0] + 1
            generations[app.pid] = next
            stamps[app.pid] = next
        }
        let primaryScreenHeight = NSScreen.screens.first?.frame.height ?? 0
        let found = await Task.detached { Self.readWindows(in: targets, primaryScreenHeight: primaryScreenHeight) }.value
        guard AccessibilityPermission.isGranted else { return }
        let grouped = Dictionary(grouping: found, by: \.pid)
        for app in targets where generations[app.pid] == stamps[app.pid] {
            windowsByPid[app.pid] = grouped[app.pid] ?? []
        }
        observeWindows()
        publish()
    }

    /// 읽은 창마다 알림을 등록하고, 사라진 창의 등록 기록은 지운다.
    private func observeWindows() {
        for (pid, windows) in windowsByPid {
            guard let observer = registry.observer(for: pid) else { continue }
            let known = observedWindows[pid] ?? []
            for window in windows where !known.contains(window.id) {
                observer.addInBackground(Self.windowNotifications, to: window.element)
            }
            observedWindows[pid] = Set(windows.map(\.id))
        }
    }

    private func publish() {
        let current = AccessibilityPermission.isGranted ? apps() : []
        let updated = current.flatMap { app in
            (windowsByPid[app.pid] ?? []).filter(\.isMinimized).map {
                MinimizedWindow(id: $0.id, pid: $0.pid, title: $0.title)
            }
        }
        if updated != minimized {
            minimized = updated
            onMinimizedChange(updated)
        }
        onChange?()
    }

    /// 마지막 읽기 때의 창 목록입니다. 손쉬운 사용 호출 없이 보관한 값을 돌려줍니다.
    func windows(pid: Int32) -> [WindowInfo] {
        windowsByPid[pid] ?? []
    }

    /// 최소화를 풀고 앱을 앞으로 가져온다. 손쉬운 사용 호출은 메인 액터 밖에서 한다.
    func restore(_ window: MinimizedWindow) {
        guard let element = windowsByPid[window.pid]?.first(where: { $0.id == window.id })?.element else { return }
        let pid = window.pid
        Task.detached {
            try? element.setAttribute(kAXMinimizedAttribute, kCFBooleanFalse)
            try? element.perform(kAXRaiseAction)
            await Self.activate(pid: pid)
        }
    }

    /// 창을 앞으로 가져온다. 최소화한 창이면 먼저 복원한다. 손쉬운 사용 호출은 메인 액터 밖에서 한다.
    func focus(_ window: WindowInfo) {
        Task.detached {
            if window.isMinimized { try? window.element.setAttribute(kAXMinimizedAttribute, kCFBooleanFalse) }
            try? window.element.setAttribute(kAXMainAttribute, kCFBooleanTrue)
            try? window.element.perform(kAXRaiseAction)
            await Self.activate(pid: window.pid)
        }
    }

    private static func activate(pid: Int32) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if app.isHidden { app.unhide() }
        app.activate()
    }

    private nonisolated static func readWindows(in apps: [RunningApp], primaryScreenHeight: Double) -> [WindowInfo] {
        apps.flatMap { app in
            let application = AXElement(application: app.pid)
            let focused = application.element(kAXFocusedWindowAttribute)
            return application.elements(kAXWindowsAttribute).map { element in
                let title: String = element.attribute(kAXTitleAttribute) ?? ""
                return WindowInfo(
                    id: "\(app.pid)-\(element.identity)", pid: app.pid, element: element,
                    title: title.isEmpty ? app.name : title,
                    isMinimized: element.attribute(kAXMinimizedAttribute) == true,
                    isMain: element.attribute(kAXMainAttribute) == true,
                    frame: element.frame.map { ScreenCoordinates.flipped($0, primaryScreenHeight: primaryScreenHeight) },
                    isFocused: focused.map { CFEqual($0.raw, element.raw) } ?? false)
            }
        }
    }
}
