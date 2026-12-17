import AppKit
import OSLog
import TaskbarCore

/// 실행 중 앱의 창 하나입니다. 제목이 비어 있으면 앱 이름을 씁니다. 표준 창, 대화상자, 플로팅 창만 읽습니다.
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
    /// 창 서버 번호(`CGWindowID`)입니다. 읽지 못하면 nil입니다.
    let windowNumber: CGWindowID?
}

/// 실행 중 앱의 창을 손쉬운 사용 알림으로 변화를 알아채 읽어 보관한다. 읽기는 메인 액터 밖에서 하며,
/// 손쉬운 사용 권한이 없으면 창이 없는 것으로 다룬다.
@MainActor
final class WindowsMonitor {
    private static let rescanInterval = Duration.seconds(30)
    /// 손쉬운 사용 권한이 바뀌면 오는 분산 알림입니다. 알림 직후에는 권한 값이 아직 바뀌지 않았을 수 있어 잠시 뒤에 확인합니다.
    private static let permissionChanged = Notification.Name("com.apple.accessibility.api")
    private static let permissionSettle = Duration.seconds(1)
    private static let debounce = Duration.milliseconds(50)
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXUIElementDestroyedNotification,
        kAXMainWindowChangedNotification, kAXFocusedWindowChangedNotification,
    ]
    /// 창 요소가 직접 보내는 알림입니다.
    private static let windowNotifications = [
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        kAXUIElementDestroyedNotification, kAXTitleChangedNotification,
        kAXMovedNotification, kAXResizedNotification,
    ]

    private var apps: @MainActor () -> [RunningApp] = { [] }
    private var task: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var permissionObserver: (any NSObjectProtocol)?
    private lazy var registry = AXAppObserverRegistry(
        notifications: WindowsMonitor.appNotifications,
        handler: { [weak self] pid, _, _ in self?.schedule(pid: pid) },
        onRegistered: { [weak self] pid, _ in self?.schedule(pid: pid) })
    private var pending: Set<Int32> = []
    private var observedWindows: [Int32: Set<String>] = [:]
    private var windowsByPid: [Int32: [WindowInfo]] = [:]
    /// 앱별 읽기 세대입니다. 읽기를 시작하거나 알림이 올 때 올라가고, 결과는 세대가 그대로일 때만 반영합니다.
    private var generations: [Int32: Int] = [:]
    private var wasGranted = false

    /// 창 목록을 다시 읽어 보관한 뒤마다 부릅니다.
    var onChange: (@MainActor () -> Void)?

    /// 앱마다 손쉬운 사용 알림을 받아 그 앱의 창만 다시 읽는다. 앱이 활성화되면 그 앱을 다시 읽고,
    /// 놓친 알림과 권한 회수에 대비해 30초마다 전체를 다시 읽는다. 권한을 얻으면 바로 전체를 읽는다.
    /// 읽기는 메인 액터 밖에서 한다.
    func start(apps: @escaping @MainActor () -> [RunningApp]) {
        stop()
        self.apps = apps
        permissionObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.permissionChanged, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.permissionMayHaveChanged() }
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                _ = self.syncObservers()
                await self.rescanAll()
                try? await Task.sleep(for: Self.rescanInterval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        permissionObserver.map(DistributedNotificationCenter.default().removeObserver)
        permissionObserver = nil
        debounceTask?.cancel()
        debounceTask = nil
        removeAllObservers()
    }

    /// 실행 중인 앱 목록이 바뀐 뒤 부른다. 앱에 맞춰 관찰자를 더하고 빼고, 활성 앱의 창을 다시 읽는다.
    func appsDidChange() {
        if syncObservers() { Task { await rescanAll() } }
        if AccessibilityPermission.isGranted, let active = apps().first(where: \.isActive) { schedule(pid: active.pid) }
    }

    private func permissionMayHaveChanged() {
        Task { [weak self] in
            try? await Task.sleep(for: Self.permissionSettle)
            guard let self, self.syncObservers() else { return }
            await self.rescanAll()
        }
    }

    /// 관찰자를 현재 앱 목록에 맞춘다. 권한을 막 얻었으면 true를 돌려준다.
    private func syncObservers() -> Bool {
        let granted = AccessibilityPermission.isGranted
        defer { wasGranted = granted }
        guard granted else {
            removeAllObservers()
            if !windowsByPid.isEmpty {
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
        onChange?()
    }

    /// 마지막 읽기 때의 창 목록입니다. 손쉬운 사용 호출 없이 보관한 값을 돌려줍니다.
    func windows(pid: Int32) -> [WindowInfo] {
        windowsByPid[pid] ?? []
    }

    private nonisolated static let exclusionLogger = Logger(subsystem: "app.taskbar.Taskbar", category: "window-filter")
    private nonisolated static let loggedExclusions = OSAllocatedUnfairLock(initialState: Set<String>())

    /// subrole 규칙으로 창을 뺀 앱을 앱마다 한 번 기록합니다. 정상 창이 사라지는지 확인하는 용도입니다.
    private nonisolated static func logSubroleExclusion(bundleID: String?, subrole: String?) {
        let key = "\(bundleID ?? "?")|\(subrole ?? "nil")"
        guard loggedExclusions.withLock({ $0.insert(key).inserted }) else { return }
        exclusionLogger.info("window excluded by subrole: app=\(bundleID ?? "?", privacy: .public) subrole=\(subrole ?? "nil", privacy: .public)")
    }

    private nonisolated static let readAttributes = [
        kAXTitleAttribute, kAXSubroleAttribute, kAXMinimizedAttribute, kAXMainAttribute, kAXPositionAttribute, kAXSizeAttribute,
    ]

    /// 창 서버 레이어를 읽습니다. 창이 없으면 nil입니다.
    private nonisolated static func layer(of windowNumber: CGWindowID) -> Int? {
        let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, windowNumber) as? [[String: Any]]
        return info?.first?[kCGWindowLayer as String] as? Int
    }

    private nonisolated static func readWindows(in apps: [RunningApp], primaryScreenHeight: Double) -> [WindowInfo] {
        apps.flatMap { app in
            let application = AXElement(application: app.pid)
            let focused = application.element(kAXFocusedWindowAttribute)
            return application.elements(kAXWindowsAttribute).compactMap { element -> WindowInfo? in
                let read = element.attributes(Self.readAttributes)
                let title: String = read?.value(kAXTitleAttribute) ?? ""
                let subrole: String? = read?.value(kAXSubroleAttribute)
                let windowNumber = element.windowNumber
                let layer = subrole == kAXDialogSubrole ? windowNumber.flatMap(Self.layer(of:)) : nil
                guard WindowFilter.isListed(bundleID: app.bundleIdentifier, subrole: subrole, title: title, layer: layer) else {
                    if !WindowFilter.isListedSubrole(subrole) { Self.logSubroleExclusion(bundleID: app.bundleIdentifier, subrole: subrole) }
                    return nil
                }
                return WindowInfo(
                    id: "\(app.pid)-\(element.identity)", pid: app.pid, element: element,
                    title: title.isEmpty ? app.name : title,
                    isMinimized: read?.value(kAXMinimizedAttribute) == true,
                    isMain: read?.value(kAXMainAttribute) == true,
                    frame: read?.frame.map { ScreenCoordinates.flipped($0, primaryScreenHeight: primaryScreenHeight) },
                    isFocused: focused.map { CFEqual($0.raw, element.raw) } ?? false,
                    windowNumber: windowNumber)
            }
        }
    }
}
