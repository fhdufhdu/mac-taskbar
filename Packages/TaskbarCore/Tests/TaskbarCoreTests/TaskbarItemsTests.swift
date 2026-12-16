import CoreGraphics
import Testing
@testable import TaskbarCore

struct TaskbarItemsTests {
    @Test func pinnableOnlyWithBundleID() {
        #expect(TaskbarItem.isPinnable(id: "com.apple.Safari"))
        #expect(!TaskbarItem.isPinnable(id: "pid:123"))
    }

    private func app(_ id: String?, pid: Int32 = 1, name: String? = nil, order: Int = 0, active: Bool = false, windows: [WindowSummary] = []) -> AppSnapshot {
        AppSnapshot(bundleID: id, pid: pid, name: name ?? id ?? "app", launchOrder: order, isActive: active, isHidden: false, windows: windows)
    }

    private func win(_ id: String, _ title: String, focused: Bool = false, frame: CGRect? = nil) -> WindowSummary {
        WindowSummary(id: id, title: title, isMinimized: false, isFocused: focused, frame: frame)
    }

    private func build(_ pins: [String], _ apps: [AppSnapshot], badges: [String: String] = [:], screen: CGRect? = nil, own: Bool = false) -> [TaskbarItem] {
        TaskbarItems.build(pins: PinList(bundleIDs: pins), apps: apps, badges: badges, screenFrame: screen, ownScreenOnly: own)
    }

    @Test func pinnedFirstThenLaunchOrder() {
        let items = build(["b", "a"], [app("c", order: 1), app("a", order: 2), app("d", order: 3)])
        #expect(items.map(\.id) == ["b", "a", "c", "d"])
        #expect(items.map(\.isPinned) == [true, true, false, false])
    }

    @Test func pinnedNotRunningHasNoWindows() {
        let item = build(["b"], [])[0]
        #expect(!item.isRunning)
        #expect(item.windows.isEmpty)
        #expect(item.label == "b")
    }

    @Test func runningFlagsAndFrontmost() {
        let item = build([], [app("a", active: true)])[0]
        #expect(item.isRunning && item.isFrontmost && !item.isPinned)
    }

    @Test func noBundleIDUsesPid() {
        let items = build(["x"], [app(nil, pid: 42)])
        #expect(items.map(\.id) == ["x", "pid:42"])
        #expect(items[1].isPinned == false)
    }

    @Test func labelIsFocusedWindowTitle() {
        let a = app("a", windows: [win("1", "첫째"), win("2", "둘째", focused: true)])
        #expect(build([], [a])[0].label == "둘째")
        let b = app("a", windows: [win("1", "첫째"), win("2", "둘째")])
        #expect(build([], [b])[0].label == "첫째")
    }

    @Test func emptyTitleFallsBackToAppName() {
        #expect(build([], [app("a", name: "앱", windows: [win("1", "  ")])])[0].label == "앱")
        #expect(build([], [app("a", name: "앱")])[0].label == "앱")
    }

    @Test func ownScreenFiltersWindows() {
        let screen = CGRect(x: 0, y: 0, width: 100, height: 100)
        let inside = win("1", "in", frame: CGRect(x: 10, y: 10, width: 20, height: 20))
        let outside = win("2", "out", frame: CGRect(x: 200, y: 0, width: 20, height: 20))
        let items = build(["p"], [app("a", order: 1, windows: [outside]), app("b", order: 2, windows: [inside, outside]), app("p", order: 3, windows: [outside])], screen: screen, own: true)
        #expect(items.map(\.id) == ["p", "b"])
        #expect(items[0].windows.isEmpty)
        #expect(items[1].windows.map(\.id) == ["1"])
        #expect(items[1].label == "in")
    }

    @Test func allScreensKeepsEverything() {
        let screen = CGRect(x: 0, y: 0, width: 100, height: 100)
        let outside = win("2", "out", frame: CGRect(x: 200, y: 0, width: 20, height: 20))
        let items = build([], [app("a", windows: [outside]), app("b", order: 1)], screen: screen, own: false)
        #expect(items.count == 2)
        #expect(items[0].windows.count == 1)
    }

    @Test func badgeAttached() {
        let items = build(["com.x"], [app("com.y", order: 1)], badges: ["com.x": "3"])
        #expect(items[0].badge == "3")
        #expect(items[1].badge == nil)
    }

    @Test func nilFrameWindowDroppedWhenOwnScreenOnly() {
        let screen = CGRect(x: 0, y: 0, width: 100, height: 100)
        let items = build(["a"], [app("a", windows: [win("1", "t", frame: nil)])], screen: screen, own: true)
        #expect(items[0].windows.isEmpty)
    }

    @Test func ownScreenWithNilScreenFrameKeepsEverything() {
        let items = build([], [app("a", windows: [win("1", "t", frame: nil)]), app("b", order: 1)], screen: nil, own: true)
        #expect(items.count == 2)
        #expect(items[0].windows.count == 1)
    }

    @Test func pinnedNamesFallback() {
        let items = TaskbarItems.build(pins: PinList(bundleIDs: ["x", "y"]), apps: [], badges: [:], screenFrame: nil, ownScreenOnly: false, pinnedNames: ["x": "엑스"])
        #expect(items.map(\.name) == ["엑스", "y"])
        #expect(items.map(\.label) == ["엑스", "y"])
    }

    @Test func sameBundleIDInstancesMerge() {
        let a1 = app("a", pid: 1, order: 1, active: false, windows: [win("1", "하나")])
        let other = app("o", pid: 3, order: 2)
        let a2 = app("a", pid: 2, order: 3, active: true, windows: [win("2", "둘")])
        let items = build([], [a2, other, a1])
        #expect(items.map(\.id) == ["a", "o"])
        #expect(items[0].windows.map(\.id) == ["1", "2"])
        #expect(items[0].isFrontmost)
        let pinned = build(["a"], [a1, a2])
        #expect(pinned.count == 1)
        #expect(pinned[0].isPinned && pinned[0].windows.count == 2)
    }

    @Test func noBundleIDNoPidUsesName() {
        let snap = AppSnapshot(bundleID: nil, pid: nil, name: "N", launchOrder: 0, isActive: false, isHidden: false, windows: [])
        #expect(build([], [snap, snap]).map(\.id) == ["name:N"])
    }
}

struct SplitByWindowTests {
    private func win(_ id: String, _ title: String, focused: Bool = false) -> WindowSummary {
        WindowSummary(id: id, title: title, isMinimized: false, isFocused: focused, frame: nil)
    }

    private func item(
        _ id: String, name: String = "앱", running: Bool = true, front: Bool = false,
        windows: [WindowSummary] = [], badge: String? = nil, attention: Bool = false
    ) -> TaskbarItem {
        TaskbarItem(
            id: id, name: name, label: name, isPinned: false, isRunning: running, isFrontmost: front,
            windows: windows, badge: badge, needsAttention: attention
        )
    }

    private func split(_ items: [TaskbarItem], order: [String: [String]] = [:]) -> [TaskbarItem] {
        TaskbarItems.splitByWindow(items, windowOrder: order)
    }

    @Test func duplicateWindowOrderEntriesDoNotCrash() {
        let result = split(
            [item("a", windows: [win("1", "첫째"), win("2", "둘째")])], order: ["a": ["2", "1", "2"]])
        #expect(result.map(\.id) == ["a#2", "a#1"])
    }

    @Test func splitsRunningAppPerWindow() {
        let result = split([item("a", windows: [win("1", "첫째"), win("2", "둘째")]), item("b", windows: [win("3", "셋째")])])
        #expect(result.map(\.id) == ["a#1", "a#2", "b#3"])
        #expect(result.map { $0.windows.map(\.id) } == [["1"], ["2"], ["3"]])
    }

    @Test func windowButtonLabelIsWindowTitle() {
        let result = split([item("a", windows: [win("1", "첫째"), win("2", "둘째")])])
        #expect(result.map(\.label) == ["첫째", "둘째"])
    }

    @Test func emptyTitleFallsBackToAppName() {
        let result = split([item("a", name: "앱", windows: [win("1", "  ")])])
        #expect(result[0].label == "앱")
    }

    @Test func onlyFocusedWindowOfFrontAppIsFrontmost() {
        let front = item("a", front: true, windows: [win("1", "x"), win("2", "y", focused: true)])
        let back = item("b", front: false, windows: [win("3", "z", focused: true)])
        let result = split([front, back])
        #expect(result.map(\.isFrontmost) == [false, true, false])
    }

    @Test func appWithoutWindowsStaysSingle() {
        let result = split([item("a")])
        #expect(result.map(\.id) == ["a"])
        #expect(result[0].windowID == nil)
    }

    @Test func pinnedNotRunningStaysSingle() {
        let result = split([item("a", running: false)])
        #expect(result.map(\.id) == ["a"])
    }

    @Test func badgeOnFirstWindowOnly() {
        let result = split([item("a", windows: [win("1", "x"), win("2", "y")], badge: "3")])
        #expect(result.map(\.badge) == ["3", nil])
    }

    @Test func attentionOnAllWindows() {
        let result = split([item("a", windows: [win("1", "x"), win("2", "y")], attention: true)])
        #expect(result.map(\.needsAttention) == [true, true])
    }

    @Test func windowButtonsKeepFirstSeenOrder() {
        let a = item("a", windows: [win("1", "x"), win("2", "y"), win("3", "z")])
        let result = split([a], order: ["a": ["3", "1", "2"]])
        #expect(result.map(\.windowID) == ["3", "1", "2"])
    }

    @Test func unknownWindowsGoLast() {
        let a = item("a", windows: [win("1", "x"), win("2", "y"), win("3", "z")])
        let result = split([a], order: ["a": ["3"]])
        #expect(result.map(\.windowID) == ["3", "1", "2"])
    }

    @Test func appIDKeptOnWindowButtons() {
        let result = split([item("a", windows: [win("1", "x")]), item("b")])
        #expect(result.map(\.appID) == ["a", "b"])
        #expect(result.map(\.windowID) == ["1", nil])
    }
}
