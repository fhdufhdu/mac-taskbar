import AppKit
import Observation
import TaskbarCore

/// 작업표시줄이 그릴 앱 목록의 원천입니다. 실행 중인 앱과 창, 핀 목록, 배지를 모아 화면별 버튼 목록으로 바꿉니다.
@MainActor @Observable
final class TaskbarStore {
    private static let pinsKey = "pins"

    let settings: SettingsStore
    var pins: PinList {
        didSet { savePins() }
    }
    /// 번들 ID별 배지 값입니다.
    var badges: [String: String] = [:]
    /// 접근성 표시 설정이 바뀔 때마다 올라갑니다. 뷰가 읽어 두면 설정이 바뀔 때 다시 그려집니다.
    private(set) var accessibilityRevision = 0
    private var snapshots: [AppSnapshot] = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let appsMonitor = RunningAppsMonitor()
    @ObservationIgnored private let windowsMonitor = WindowsMonitor()
    @ObservationIgnored private var runningApps: [RunningApp] = []
    /// 앱을 처음 본 순서입니다. 앱을 실행하는 동안 유지합니다.
    @ObservationIgnored private var launchOrders: [Int32: Int] = [:]
    @ObservationIgnored private var pinnedNames: [String: String] = [:]
    /// 이름을 이미 찾아 본 핀입니다. 찾지 못한 핀도 다시 찾지 않습니다.
    @ObservationIgnored private var lookedUpPinNames: Set<String> = []
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private var accessibilityObserver: (any NSObjectProtocol)?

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
        windowsMonitor.onChange = { [weak self] in self?.rebuildSnapshots() }
        windowsMonitor.start(apps: { [weak self] in self?.runningApps ?? [] }, onChange: { _ in })
        appsMonitor.start { [weak self] apps in
            guard let self else { return }
            runningApps = apps
            for app in apps where launchOrders[app.pid] == nil {
                launchOrders[app.pid] = launchOrders.count
            }
            windowsMonitor.appsDidChange()
            rebuildSnapshots()
        }
    }

    /// 화면에 놓을 버튼 목록입니다. 설정이 "자기 화면 창만"이면 그 화면에 있는 창만 셉니다.
    func items(for screen: NSScreen) -> [TaskbarItem] {
        TaskbarItems.build(
            pins: pins,
            apps: snapshots,
            badges: badges,
            screenFrame: screen.frame,
            ownScreenOnly: settings.settings.showOnlyOwnScreenWindows,
            pinnedNames: names(forPinsNotIn: snapshots))
    }

    func icon(for item: TaskbarItem) -> NSImage {
        if let cached = icons[item.id] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: appURL(for: item.id)?.path ?? "")
        icons[item.id] = icon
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
    }

    private static func sameSnapshots(_ lhs: [AppSnapshot], _ rhs: [AppSnapshot]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { a, b in
            a.bundleID == b.bundleID && a.pid == b.pid && a.name == b.name && a.launchOrder == b.launchOrder
                && a.isActive == b.isActive && a.isHidden == b.isHidden && a.windows == b.windows
        }
    }

    private func appURL(for itemID: String) -> URL? {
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

    private func savePins() {
        guard let data = try? JSONEncoder().encode(pins) else { return }
        defaults.set(data, forKey: Self.pinsKey)
    }
}
