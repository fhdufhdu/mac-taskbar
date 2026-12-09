import AppKit
import TaskbarCore

/// 앱 버튼과 휴지통 우클릭 메뉴의 항목입니다. 창 목록은 보관해 둔 값을 쓰며 손쉬운 사용 호출을 하지 않습니다.
@MainActor
enum ContextMenuEntries {
    static func app(_ item: TaskbarItem, store: TaskbarStore) -> [MenuEntry] {
        item.isRunning ? runningEntries(item, store: store) : pinnedEntries(item, store: store)
    }

    static func trash(store: TaskbarStore) -> [MenuEntry] {
        store.trash.retryIfDenied()
        return [
            .item(MenuItem(title: "열기", action: { store.trash.openTrash() })),
            .separator,
            .item(MenuItem(title: "휴지통 비우기", isEnabled: store.trash.canEmpty, action: { store.trash.emptyTrash() })),
        ]
    }

    /// 실행 중이 아닌 고정 앱은 열기와 고정 해제만 보입니다.
    private static func pinnedEntries(_ item: TaskbarItem, store: TaskbarStore) -> [MenuEntry] {
        [
            .item(MenuItem(title: "열기", action: { AppActions.launch(bundleID: item.id) })),
            .separator,
        ] + moveItems(item, store: store).map(MenuEntry.item) + [.item(unpinItem(item, store: store))]
    }

    private static func runningEntries(_ item: TaskbarItem, store: TaskbarStore) -> [MenuEntry] {
        let pids = store.pids(for: item)
        let infos = store.allWindowInfos(for: item)
        let infosByID = Dictionary(infos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries: [MenuEntry] = []

        for summary in item.windows {
            let title = summary.isMinimized ? "\(summary.title) (최소화됨)" : summary.title
            entries.append(.item(MenuItem(title: title, isChecked: summary.isFocused, action: {
                guard let window = infosByID[summary.id] else { return }
                window.isMinimized ? AppActions.restore(window) : AppActions.raise(window)
            })))
        }
        if !item.windows.isEmpty { entries.append(.separator) }

        entries.append(.item(MenuItem(title: "기본 창 표시", action: {
            showMainWindow(pid: infos.first?.pid ?? pids.first, windows: infos)
        })))
        entries.append(.separator)

        let options = optionsSubmenu(item, store: store)
        if !options.isEmpty {
            entries.append(.item(MenuItem(title: "옵션", submenu: options)))
            entries.append(.separator)
        }

        entries.append(.item(MenuItem(
            title: "모든 윈도우 보기", isEnabled: AccessibilityPermission.isGranted,
            action: { AppActions.showAllWindows(infos, pids: pids) })))
        entries.append(.item(MenuItem(title: "가리기", action: { pids.forEach(AppActions.hide) })))
        entries.append(.item(MenuItem(
            title: "종료", action: { quit(pids, force: false) },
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

    /// 옵션 아래에는 Finder에서 보기, 고정한 앱의 순서 이동, 고정·고정 해제가 놓입니다. 번들 ID가 없는 앱은 고정할 수 없습니다.
    private static func optionsSubmenu(_ item: TaskbarItem, store: TaskbarStore) -> [MenuEntry] {
        var entries: [MenuEntry] = []
        if let url = store.appURL(for: item.id) {
            entries.append(.item(MenuItem(title: "Finder에서 보기", action: { AppActions.reveal(url) })))
        }
        entries.append(contentsOf: moveItems(item, store: store).map(MenuEntry.item))
        if TaskbarItem.isPinnable(id: item.id) {
            entries.append(.item(item.isPinned ? unpinItem(item, store: store) : MenuItem(
                title: "작업표시줄에 고정", leadingSymbol: "pin", action: { store.pins.pin(item.id) })))
        }
        return entries
    }

    /// 고정한 앱을 한 칸씩 옮기는 항목입니다. 끌어서 옮기는 동작의 키보드·보조 기술 대안이며, 끝에서는 흐리게 보입니다.
    private static func moveItems(_ item: TaskbarItem, store: TaskbarStore) -> [MenuItem] {
        guard item.isPinned else { return [] }
        return [
            MenuItem(
                title: "왼쪽으로 이동", isEnabled: store.canMovePinned(item.id, by: -1), leadingSymbol: "arrow.left",
                action: { store.movePinned(item.id, by: -1) }),
            MenuItem(
                title: "오른쪽으로 이동", isEnabled: store.canMovePinned(item.id, by: 1), leadingSymbol: "arrow.right",
                action: { store.movePinned(item.id, by: 1) }),
        ]
    }

    private static func unpinItem(_ item: TaskbarItem, store: TaskbarStore) -> MenuItem {
        MenuItem(title: "작업표시줄에서 고정 해제", leadingSymbol: "pin.slash", action: { store.pins.unpin(item.id) })
    }
}
