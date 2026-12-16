import AppKit
import Observation
import TaskbarCore

/// 작업표시줄이 그릴 앱 목록의 원천입니다. 실행 중인 앱과 창, 핀 목록, 배지를 모아 화면별 버튼 목록으로 바꿉니다.
@MainActor @Observable
final class TaskbarStore {
    private static let pinsKey = "pins"

    let settings: SettingsStore
    let trash = TrashService()
    var pins: PinList {
        didSet { savePins() }
    }
    /// 번들 ID별 배지 값입니다.
    var badges: [String: String] = [:]
    /// 주의를 요청한(Dock에서 튀어 오른) 앱의 번들 ID입니다. 사용자가 그 앱으로 전환하거나 앱이 끝나면 빠집니다.
    var attention: Set<String> = []
    /// 접근성 표시 설정이 바뀔 때마다 올라갑니다. 뷰가 읽어 두면 설정이 바뀔 때 다시 그려집니다.
    private(set) var accessibilityRevision = 0
    private var snapshots: [AppSnapshot] = []
    /// 앱 버튼 ID별 창 ID를 처음 보인 순서로 쌓은 목록입니다. 창마다 단추를 나눌 때 같은 앱 안의 순서가 됩니다. 사라진 창은 빠집니다.
    private(set) var windowOrder: [String: [String]] = [:]

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let appsMonitor = RunningAppsMonitor()
    @ObservationIgnored private let windowsMonitor = WindowsMonitor()
    @ObservationIgnored private let badgeReader = DockBadgeReader()
    @ObservationIgnored private var runningApps: [RunningApp] = []
    /// 앱을 처음 본 순서입니다. 앱을 실행하는 동안 유지합니다.
    @ObservationIgnored private var launchOrders: [Int32: Int] = [:]
    @ObservationIgnored private var pinnedNames: [String: String] = [:]
    /// 이름을 이미 찾아 본 핀입니다. 찾지 못한 핀도 다시 찾지 않습니다.
    @ObservationIgnored private var lookedUpPinNames: Set<String> = []
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private var accessibilityObserver: (any NSObjectProtocol)?
    @ObservationIgnored private let warmProvider = ThumbnailProvider()
    @ObservationIgnored private var thumbnailWarmer: Task<Void, Never>?
    private static let warmInterval: Duration = .seconds(2)
    /// 버튼을 왼쪽 클릭할 때 버튼 ID로 부릅니다.
    @ObservationIgnored var onItemClick: ((String) -> Void)?
    /// 버튼을 눌러 마지막으로 최소화한 창의 `id`입니다. 키는 버튼(앱)의 `id`입니다.
    @ObservationIgnored private var minimizedByClick: [String: String] = [:]

    init(settings: SettingsStore, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.pinsKey), let saved = try? JSONDecoder().decode(PinList.self, from: data) {
            pins = saved
        } else {
            let dockSettings = UserDefaults(suiteName: "com.apple.dock")?.dictionaryRepresentation() ?? [:]
            pins = PinList.importing(dockPlist: dockSettings)
            savePins()
        }
    }

    func start() {
        Theme.startObservingAccessibility()
        accessibilityObserver = NotificationCenter.default.addObserver(
            forName: Theme.accessibilityDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.accessibilityRevision += 1 }
        }
        trash.start()
        badgeReader.start { [weak self] state in
            guard let self else { return }
            var byBundleID: [String: String] = [:]
            for (url, label) in state.badges {
                if let id = Bundle(url: url)?.bundleIdentifier { byBundleID[id] = label }
            }
            if byBundleID != badges { badges = byBundleID }
            noteBouncing(state.bouncing)
        }
        windowsMonitor.onChange = { [weak self] in self?.rebuildSnapshots() }
        windowsMonitor.start(apps: { [weak self] in self?.runningApps ?? [] })
        appsMonitor.start { [weak self] apps in
            guard let self else { return }
            runningApps = apps
            let stillWaiting = attention.filter { id in apps.contains { $0.bundleIdentifier == id && !$0.isActive } }
            if stillWaiting != attention { attention = stillWaiting }
            QuittingApps.shared.prune(running: Set(apps.map(\.pid)))
            for app in apps where launchOrders[app.pid] == nil {
                launchOrders[app.pid] = launchOrders.count
            }
            windowsMonitor.appsDidChange()
            rebuildSnapshots()
        }
        startWarmingThumbnails()
    }

    /// "백그라운드에서 창 캡처" 설정이 켜져 있는 동안 맨 앞 앱의 포커스 창을 `warmInterval`마다 캡처해 둡니다.
    /// 최소화된 창은 캡처할 수 없어서, 미리보기를 연 적 없는 창도 최소화된 뒤에는 이렇게 캡처해 둔 이미지를 보여 줍니다.
    /// 설정은 매번 캡처 직전에 읽으므로 바꾸면 다음 차례부터 적용됩니다.
    private func startWarmingThumbnails() {
        thumbnailWarmer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.warmInterval)
                await self?.warmFocusedThumbnail()
            }
        }
    }

    private func warmFocusedThumbnail() async {
        guard settings.settings.captureWindowsInBackground,
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let pid = app.processIdentifier
        let targets = windowsMonitor.windows(pid: pid).filter { $0.isFocused && !$0.isMinimized }.map {
            WindowSummary(id: $0.id, title: $0.title, isMinimized: false, isFocused: true,
                          frame: $0.frame, windowNumber: $0.windowNumber)
        }
        guard !targets.isEmpty else { return }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let maxSize = CGSize(width: DesignTokens.thumbWidth * scale, height: DesignTokens.thumbHeight * scale)
        _ = await warmProvider.thumbnails(for: targets, pid: pid, maxSize: maxSize)
    }

    /// 화면에 놓을 버튼 목록입니다. 설정이 "자기 화면 창만"이면 그 화면에 있는 창만 셉니다.
    func items(for screen: NSScreen) -> [TaskbarItem] {
        TaskbarItems.build(
            pins: pins,
            apps: snapshots,
            badges: badges,
            attention: attention,
            screenFrame: screen.frame,
            ownScreenOnly: settings.settings.showOnlyOwnScreenWindows,
            pinnedNames: names(forPinsNotIn: snapshots))
    }

    /// 창 단추가 속한 앱 단추입니다. 앱 단추는 자기 자신입니다.
    func appItem(for button: TaskbarItem, on screen: NSScreen) -> TaskbarItem? {
        items(for: screen).first { $0.id == button.appID }
    }

    /// 버튼이 속한 앱의 창을 손쉬운 사용 정보와 함께 돌려줍니다. 순서는 앱 버튼의 창 목록을 따릅니다.
    func windowInfos(for item: TaskbarItem, on screen: NSScreen) -> [WindowInfo] {
        let shown = appItem(for: item, on: screen)?.windows ?? []
        let infos = Dictionary(
            pids(for: item).flatMap { windowsMonitor.windows(pid: $0) }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        return shown.compactMap { infos[$0.id] }
    }

    /// 버튼을 왼쪽 클릭했을 때의 동작을 지금 상태로 정해 실행합니다.
    func click(_ item: TaskbarItem) {
        onItemClick?(item.appID)
        let pids = pids(for: item)
        QuittingApps.shared.unmark(pids)
        let allWindows = pids.flatMap { windowsMonitor.windows(pid: $0) }
        let current = currentItem(for: item, pids: pids, allWindows: allWindows)
        let isHidden = !pids.isEmpty && pids.allSatisfy { NSRunningApplication(processIdentifier: $0)?.isHidden == true }
        func window(_ id: String) -> WindowInfo? { allWindows.first { $0.id == id } }

        let action = ClickAction.decide(for: current, isHidden: isHidden, minimizedByClick: minimizedByClick[item.id])
        switch action {
        case .minimize(let id): minimizedByClick[item.id] = id
        case .restore(let id) where minimizedByClick[item.id] == id: minimizedByClick[item.id] = nil
        default: break
        }
        switch action {
        case .launch: AppActions.launch(bundleID: item.appID)
        case .unhide: AppActions.unhide(pids: pids)
        case .reopen: pids.first.map(AppActions.reopen)
        case .raise(let id): window(id).map(AppActions.raise)
        case .minimize(let id): window(id).map(AppActions.minimize)
        case .restore(let id): window(id).map(AppActions.restore)
        }
    }

    /// 버튼에 보이는 창의 최소화·포커스 상태를 손쉬운 사용으로 지금 읽어 클릭 결정용 항목을 만듭니다.
    private func currentItem(for item: TaskbarItem, pids: [Int32], allWindows: [WindowInfo]) -> TaskbarItem {
        let shown = Set(item.windows.map(\.id))
        let focusedIDs = Set(pids.compactMap { AXElement(application: $0).element(kAXFocusedWindowAttribute)?.identity })
        let windows = allWindows.filter { shown.contains($0.id) }.map { window in
            WindowSummary(
                id: window.id, title: window.title,
                isMinimized: window.element.attribute(kAXMinimizedAttribute) == true,
                isFocused: focusedIDs.contains(window.element.identity),
                frame: window.frame)
        }
        return TaskbarItem(
            id: item.id, name: item.name, label: item.label, isPinned: item.isPinned,
            isRunning: !pids.isEmpty,
            isFrontmost: pids.contains { NSRunningApplication(processIdentifier: $0)?.isActive == true },
            windows: windows, badge: item.badge, needsAttention: item.needsAttention,
            appID: item.appID, windowID: item.windowID)
    }

    /// 튀어 오르는 Dock 항목 가운데, 실행을 마쳤고 맨 앞이 아닌 앱을 주의 요청으로 기록합니다.
    /// 실행 중에 튀는 항목과 이미 맨 앞인 앱(주의 요청이 효과 없음)은 뺍니다.
    private func noteBouncing(_ urls: Set<URL>) {
        var updated = attention
        for url in urls {
            guard let id = Bundle(url: url)?.bundleIdentifier,
                  let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first,
                  app.isFinishedLaunching, !app.isActive
            else { continue }
            updated.insert(id)
        }
        if updated != attention { attention = updated }
    }

    /// 실행 중인 모든 앱 버튼의 id입니다. 화면 설정과 상관없습니다.
    var runningItemIDs: Set<String> {
        Set(runningApps.map { $0.bundleIdentifier ?? "pid:\($0.pid)" })
    }

    /// 버튼이 속한 앱의 실행 중인 프로세스입니다.
    func pids(for item: TaskbarItem) -> [Int32] {
        if item.appID.hasPrefix("pid:"), let pid = Int32(item.appID.dropFirst(4)) {
            return runningApps.contains { $0.pid == pid } ? [pid] : []
        }
        return runningApps.filter { $0.bundleIdentifier == item.appID }.map(\.pid)
    }

    /// 버튼에 속한 모든 프로세스의 창입니다. 화면 설정과 상관없이 보관한 값 전체입니다.
    func allWindowInfos(for item: TaskbarItem) -> [WindowInfo] {
        pids(for: item).flatMap { windowsMonitor.windows(pid: $0) }
    }

    func icon(for item: TaskbarItem) -> NSImage {
        if let cached = icons[item.appID] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: appURL(for: item.appID)?.path ?? "")
        icons[item.appID] = icon
        return icon
    }

    private func rebuildSnapshots() {
        let updated = runningApps.map { app in
            AppSnapshot(
                bundleID: app.bundleIdentifier,
                pid: app.pid,
                name: app.name,
                launchOrder: launchOrders[app.pid] ?? Int.max,
                isActive: app.isActive,
                isHidden: app.isHidden,
                windows: windowsMonitor.windows(pid: app.pid).map {
                    WindowSummary(id: $0.id, title: $0.title, isMinimized: $0.isMinimized,
                                  isFocused: $0.isFocused, frame: $0.frame)
                })
        }
        if !Self.sameSnapshots(updated, snapshots) { snapshots = updated }

        var current: [String: [String]] = [:]
        for app in updated {
            let appID = app.bundleID ?? app.pid.map { "pid:\($0)" } ?? "name:\(app.name)"
            current[appID, default: []].append(contentsOf: app.windows.map(\.id))
        }
        var order: [String: [String]] = [:]
        for (appID, ids) in current {
            var seen = Set<String>()
            let alive = Set(ids)
            let kept = (windowOrder[appID] ?? []).filter { alive.contains($0) && seen.insert($0).inserted }
            order[appID] = kept + ids.filter { seen.insert($0).inserted }
        }
        if order != windowOrder { windowOrder = order }
    }

    private static func sameSnapshots(_ lhs: [AppSnapshot], _ rhs: [AppSnapshot]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { a, b in
            a.bundleID == b.bundleID && a.pid == b.pid && a.name == b.name && a.launchOrder == b.launchOrder
                && a.isActive == b.isActive && a.isHidden == b.isHidden && a.windows == b.windows
        }
    }

    func appURL(for itemID: String) -> URL? {
        if let url = runningApps.first(where: { $0.bundleIdentifier == itemID })?.bundleURL { return url }
        if itemID.hasPrefix("pid:"), let pid = Int32(itemID.dropFirst(4)),
           let url = runningApps.first(where: { $0.pid == pid })?.bundleURL { return url }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: itemID)
    }

    /// 실행 중이 아닌 핀의 표시 이름을 앱 파일 이름에서 읽습니다.
    private func names(forPinsNotIn apps: [AppSnapshot]) -> [String: String] {
        let running = Set(apps.compactMap(\.bundleID))
        for id in pins.bundleIDs where !running.contains(id) && !lookedUpPinNames.contains(id) {
            lookedUpPinNames.insert(id)
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { continue }
            let name = FileManager.default.displayName(atPath: url.path)
            pinnedNames[id] = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }
        return pinnedNames
    }

    /// 끌어 놓은 버튼을 고정 목록의 `index` 자리에 놓습니다. 번들 ID가 없는 앱(`pid:`)은 고정하지 않습니다.
    func dropOnPins(_ id: String, atInsertionIndex index: Int) {
        guard pins.contains(id) || TaskbarItem.isPinnable(id: id) else { return }
        var updated = pins
        updated.place(id, atInsertionIndex: index)
        if updated != pins { pins = updated }
    }

    /// 고정한 앱을 `offset`칸 옮깁니다. VoiceOver 순서 이동 동작이 씁니다.
    func movePinned(_ id: String, by offset: Int) {
        var updated = pins
        updated.movePinned(id, by: offset)
        if updated != pins { pins = updated }
    }

    /// 고정한 앱을 `offset`칸 옮길 자리가 있는지 알려 줍니다.
    func canMovePinned(_ id: String, by offset: Int) -> Bool {
        guard let index = pins.bundleIDs.firstIndex(of: id) else { return false }
        return pins.bundleIDs.indices.contains(index + offset)
    }

    private func savePins() {
        guard let data = try? JSONEncoder().encode(pins) else { return }
        defaults.set(data, forKey: Self.pinsKey)
    }
}
