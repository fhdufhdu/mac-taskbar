import Testing
@testable import TaskbarCore

struct ClickActionTests {
    private func win(_ id: String, minimized: Bool = false, focused: Bool = false) -> WindowSummary {
        WindowSummary(id: id, title: id, isMinimized: minimized, isFocused: focused, frame: nil)
    }

    private func item(running: Bool = true, frontmost: Bool = false, windows: [WindowSummary] = []) -> TaskbarItem {
        TaskbarItem(id: "app", name: "App", label: "App", isPinned: false, isRunning: running,
                    isFrontmost: frontmost, windows: windows, badge: nil)
    }

    @Test func notRunningLaunches() {
        #expect(ClickAction.decide(for: item(running: false), isHidden: false) == .launch)
    }

    @Test func hiddenUnhides() {
        #expect(ClickAction.decide(for: item(windows: [win("w")]), isHidden: true) == .unhide)
    }

    @Test func noWindowsActivates() {
        #expect(ClickAction.decide(for: item(), isHidden: false) == .activateApp)
    }

    @Test func multipleWindowsShowsList() {
        #expect(ClickAction.decide(for: item(windows: [win("a"), win("b")]), isHidden: false) == .showWindows)
    }

    @Test func singleMinimizedRestores() {
        #expect(ClickAction.decide(for: item(windows: [win("w", minimized: true)]), isHidden: false) == .restore(windowID: "w"))
    }

    @Test func singleFrontFocusedMinimizes() {
        #expect(ClickAction.decide(for: item(frontmost: true, windows: [win("w", focused: true)]), isHidden: false) == .minimize(windowID: "w"))
    }

    @Test func singleBackgroundRaises() {
        #expect(ClickAction.decide(for: item(windows: [win("w", focused: true)]), isHidden: false) == .raise(windowID: "w"))
        #expect(ClickAction.decide(for: item(frontmost: true, windows: [win("w")]), isHidden: false) == .raise(windowID: "w"))
    }
}
