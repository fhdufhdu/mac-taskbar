import CoreGraphics
import Testing
@testable import TaskbarCore

struct TaskbarItemsTests {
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
}
