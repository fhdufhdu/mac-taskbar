import AppKit
import TaskbarCore

/// 앱 버튼과 휴지통 우클릭 메뉴의 항목입니다. 창 목록은 보관해 둔 값을 쓰며 손쉬운 사용 호출을 하지 않습니다.
@MainActor
enum ContextMenuEntries {
    /// `newWindow`는 앱 메뉴 막대에서 찾은 ⌘N 항목입니다. nil이면 "새 창"을 넣지 않습니다.
    static func app(_ item: TaskbarItem, store: TaskbarStore, newWindow: NewWindowMenu.Item?) -> [MenuEntry] {
        item.isRunning ? runningEntries(item, store: store, newWindow: newWindow) : pinnedEntries(item, store: store)
    }

    static func trash(store: TaskbarStore) -> [MenuEntry] {
        store.trash.retryIfDenied()
        return [
            .item(MenuItem(title: "열기", leadingSymbol: "folder", action: { store.trash.openTrash() })),
            .separator,
            .item(MenuItem(
                title: "휴지통 비우기", isEnabled: store.trash.canEmpty, leadingSymbol: "trash",
                action: { store.trash.emptyTrash() })),
        ]
    }

    /// 실행 중이 아닌 고정 앱은 앱 이름(열기)과 고정 해제만 보입니다.
    private static func pinnedEntries(_ item: TaskbarItem, store: TaskbarStore) -> [MenuEntry] {
        [
            .item(MenuItem(title: item.name, leadingImage: store.icon(for: item), action: { AppActions.launch(bundleID: item.appID) })),
            .item(unpinItem(item, store: store)),
        ]
    }

    /// 위에는 열린 창과 앱 작업을, 작업표시줄에 가까운 아래에는 앱 이름, 고정, 종료를 둡니다.
    private static func runningEntries(_ item: TaskbarItem, store: TaskbarStore, newWindow: NewWindowMenu.Item?) -> [MenuEntry] {
        let pids = store.pids(for: item)
        let infos = store.allWindowInfos(for: item)
        let infosByID = Dictionary(infos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries: [MenuEntry] = []

        if !item.windows.isEmpty {
            entries.append(.header("열린 창"))
            for summary in item.windows {
                let title = summary.isMinimized ? "\(summary.title) (최소화됨)" : summary.title
                entries.append(.item(MenuItem(title: title, isChecked: summary.isFocused, leadingSymbol: "macwindow", action: {
                    guard let window = infosByID[summary.id] else { return }
                    window.isMinimized ? AppActions.restore(window) : AppActions.raise(window)
                })))
            }
            entries.append(.separator)
        }

        entries.append(.header("작업"))
        if let newWindow {
            entries.append(.item(MenuItem(
                title: "새 창", leadingSymbol: "plus.rectangle.on.rectangle",
                action: { AppActions.press(newWindow.element, pid: newWindow.pid) })))
        }
        entries.append(.item(MenuItem(
            title: "모든 윈도우 보기", isEnabled: AccessibilityPermission.isGranted, leadingSymbol: "rectangle.3.group",
            action: { AppActions.showAllWindows(infos, pids: pids) })))
        entries.append(.item(MenuItem(title: "가리기", leadingSymbol: "eye.slash", action: { pids.forEach(AppActions.hide) })))
        if let url = store.appURL(for: item.appID) {
            entries.append(.item(MenuItem(title: "Finder에서 보기", leadingSymbol: "folder", action: { AppActions.reveal(url) })))
        }
        entries.append(.separator)

        entries.append(.item(MenuItem(title: item.name, leadingImage: store.icon(for: item), action: {
            showMainWindow(pid: infos.first?.pid ?? pids.first, windows: infos)
        })))
        if TaskbarItem.isPinnable(id: item.appID) {
            entries.append(.item(item.isPinned ? unpinItem(item, store: store) : MenuItem(
                title: "작업표시줄에 고정", leadingSymbol: "pin", action: { store.pins.pin(item.appID) })))
        }
        entries.append(.item(MenuItem(
            title: "종료", leadingSymbol: "xmark", action: { quit(pids, force: false) },
            optionAlternate: .init(title: "강제 종료") { quit(pids, force: true) })))
        return entries
    }

    /// 보이는 창이 모두 최소화돼 있으면 주 창을 복원하고, 아니면 앱을 앞으로 가져옵니다.
    private static func showMainWindow(pid: Int32?, windows: [WindowInfo]) {
        if !windows.isEmpty, windows.allSatisfy(\.isMinimized) {
            AppActions.restore(windows.first(where: \.isMain) ?? windows[0])
        } else if let pid {
            AppActions.showMainWindow(pid: pid, hasWindows: !windows.isEmpty)
        }
    }

    private static func quit(_ pids: [Int32], force: Bool) {
        for pid in pids { AppActions.quit(pid: pid, force: force) }
    }

    private static func unpinItem(_ item: TaskbarItem, store: TaskbarStore) -> MenuItem {
        MenuItem(title: "작업표시줄에서 고정 해제", leadingSymbol: "pin.slash", action: { store.pins.unpin(item.appID) })
    }
}
