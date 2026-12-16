import CoreGraphics
import Foundation

public struct WindowSummary: Sendable, Equatable {
    public let id: String
    public let title: String
    public let isMinimized: Bool
    public let isFocused: Bool
    public let frame: CGRect?
    /// 창 서버 번호(`CGWindowID`)입니다. 모르면 nil입니다.
    public let windowNumber: UInt32?

    public init(id: String, title: String, isMinimized: Bool, isFocused: Bool, frame: CGRect?, windowNumber: UInt32? = nil) {
        self.id = id
        self.title = title
        self.isMinimized = isMinimized
        self.isFocused = isFocused
        self.frame = frame
        self.windowNumber = windowNumber
    }
}

public struct AppSnapshot: Sendable {
    public let bundleID: String?
    public let pid: Int32?
    public let name: String
    public let launchOrder: Int
    public let isActive: Bool
    public let isHidden: Bool
    public let windows: [WindowSummary]

    public init(bundleID: String?, pid: Int32?, name: String, launchOrder: Int, isActive: Bool, isHidden: Bool, windows: [WindowSummary]) {
        self.bundleID = bundleID
        self.pid = pid
        self.name = name
        self.launchOrder = launchOrder
        self.isActive = isActive
        self.isHidden = isHidden
        self.windows = windows
    }
}

public struct TaskbarItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let label: String
    public let isPinned: Bool
    public let isRunning: Bool
    public let isFrontmost: Bool
    public let windows: [WindowSummary]
    public let badge: String?
    /// 앱이 주의를 요청했고 아직 사용자가 그 앱으로 전환하지 않았으면 true입니다.
    public let needsAttention: Bool
    /// 앱을 가리키는 ID입니다. 앱 단추는 `id`와 같고, 창 단추는 그 창이 속한 앱 단추의 `id`입니다.
    public let appID: String
    /// 창 단추일 때만 그 창의 ID입니다.
    public let windowID: String?

    public init(
        id: String, name: String, label: String, isPinned: Bool, isRunning: Bool, isFrontmost: Bool,
        windows: [WindowSummary], badge: String?, needsAttention: Bool = false,
        appID: String? = nil, windowID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.label = label
        self.isPinned = isPinned
        self.isRunning = isRunning
        self.isFrontmost = isFrontmost
        self.windows = windows
        self.badge = badge
        self.needsAttention = needsAttention
        self.appID = appID ?? id
        self.windowID = windowID
    }

    /// 실행 중이고 열린 창이 있는 단추만 레이블을 그립니다.
    public var showsLabel: Bool { isRunning && !windows.isEmpty }

    /// 번들 ID가 있는 버튼만 고정할 수 있습니다. 번들 ID가 없는 앱의 버튼 ID는 `pid:`로 시작합니다.
    public static func isPinnable(id: String) -> Bool {
        !id.hasPrefix("pid:")
    }
}

public enum TaskbarItems {
    /// 고정한 앱을 핀 순서대로, 이어서 고정하지 않은 실행 중 앱을 실행 순서대로 놓은 버튼 목록을 만듭니다.
    /// `ownScreenOnly`가 true이면 중심이 `screenFrame` 안에 있는 창만 남기고, 남은 창이 없는 비고정 앱은 뺍니다.
    public static func build(
        pins: PinList,
        apps: [AppSnapshot],
        badges: [String: String],
        attention: Set<String> = [],
        screenFrame: CGRect?,
        ownScreenOnly: Bool,
        pinnedNames: [String: String] = [:]
    ) -> [TaskbarItem] {
        let sorted = apps.enumerated()
            .sorted { ($0.element.launchOrder, $0.offset) < ($1.element.launchOrder, $1.offset) }
            .map(\.element)
        var groups: [(id: String, apps: [AppSnapshot])] = []
        var groupIndex: [String: Int] = [:]
        for app in sorted {
            let id = appID(for: app)
            if let index = groupIndex[id] {
                groups[index].apps.append(app)
            } else {
                groupIndex[id] = groups.count
                groups.append((id, [app]))
            }
        }
        let merged: [String: AppSnapshot] = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, merge($0.apps)) })

        func filtered(_ windows: [WindowSummary]) -> [WindowSummary] {
            guard ownScreenOnly, let screenFrame else { return windows }
            return windows.filter { window in
                guard let frame = window.frame else { return false }
                return screenFrame.contains(CGPoint(x: frame.midX, y: frame.midY))
            }
        }

        func item(id: String, snapshot: AppSnapshot?, isPinned: Bool, fallbackName: String) -> TaskbarItem {
            let name = snapshot?.name ?? fallbackName
            let windows = filtered(snapshot?.windows ?? [])
            return TaskbarItem(
                id: id,
                name: name,
                label: label(windows: windows, appName: name),
                isPinned: isPinned,
                isRunning: snapshot != nil,
                isFrontmost: snapshot?.isActive ?? false,
                windows: windows,
                badge: badges[id],
                needsAttention: attention.contains(id)
            )
        }

        var items = pins.bundleIDs.map { id in
            item(id: id, snapshot: merged[id], isPinned: true, fallbackName: pinnedNames[id] ?? id)
        }
        for group in groups where !pins.contains(group.id) {
            let built = item(id: group.id, snapshot: merged[group.id], isPinned: false, fallbackName: group.id)
            if ownScreenOnly, screenFrame != nil, built.windows.isEmpty { continue }
            items.append(built)
        }
        return items
    }

    /// 창이 있는 실행 중 앱 단추를 창마다 하나씩 나눕니다. 나머지 단추는 그대로 둡니다.
    /// 앱 순서는 유지하고, 앱 안에서는 `windowOrder[appID]`(창이 처음 보인 순서의 창 ID)를 따르며 목록에 없는 창은 원래 순서로 뒤에 놓습니다.
    public static func splitByWindow(_ items: [TaskbarItem], windowOrder: [String: [String]]) -> [TaskbarItem] {
        items.flatMap { item -> [TaskbarItem] in
            guard item.isRunning, !item.windows.isEmpty else { return [item] }
            let rank = Dictionary((windowOrder[item.id] ?? []).enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            let ordered = item.windows.enumerated()
                .sorted { (rank[$0.element.id] ?? Int.max, $0.offset) < (rank[$1.element.id] ?? Int.max, $1.offset) }
                .map(\.element)
            return ordered.enumerated().map { index, window in
                TaskbarItem(
                    id: "\(item.id)#\(window.id)",
                    name: item.name,
                    label: window.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? item.name : window.title,
                    isPinned: item.isPinned,
                    isRunning: true,
                    isFrontmost: item.isFrontmost && window.isFocused,
                    windows: [window],
                    badge: index == 0 ? item.badge : nil,
                    needsAttention: item.needsAttention,
                    appID: item.id,
                    windowID: window.id
                )
            }
        }
    }

    /// 스냅샷이 속한 앱 단추의 ID입니다. 번들 ID, 없으면 `pid:`, 그것도 없으면 `name:`입니다.
    public static func appID(for app: AppSnapshot) -> String {
        app.bundleID ?? app.pid.map { "pid:\($0)" } ?? "name:\(app.name)"
    }

    /// 같은 버튼에 속한 인스턴스를 하나로 합칩니다. `apps`는 실행 순서대로 정렬되어 있어야 합니다.
    private static func merge(_ apps: [AppSnapshot]) -> AppSnapshot {
        let first = apps[0]
        return AppSnapshot(
            bundleID: first.bundleID,
            pid: first.pid,
            name: first.name,
            launchOrder: first.launchOrder,
            isActive: apps.contains(where: \.isActive),
            isHidden: apps.allSatisfy(\.isHidden),
            windows: apps.flatMap(\.windows)
        )
    }

    private static func label(windows: [WindowSummary], appName: String) -> String {
        let title = (windows.first(where: \.isFocused) ?? windows.first)?.title ?? ""
        return title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? appName : title
    }
}
