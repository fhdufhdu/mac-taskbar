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

    @Test func hiddenWithoutWindowsReopens() {
        #expect(ClickAction.decide(for: item(), isHidden: true) == .reopen)
    }

    @Test func noWindowsReopens() {
        #expect(ClickAction.decide(for: item(), isHidden: false) == .reopen)
    }

    @Test func topMinimizedRestores() {
        #expect(ClickAction.decide(for: item(windows: [win("w", minimized: true)]), isHidden: false) == .restore(windowID: "w"))
    }

    @Test func topFrontFocusedMinimizes() {
        #expect(ClickAction.decide(for: item(frontmost: true, windows: [win("w", focused: true)]), isHidden: false) == .minimize(windowID: "w"))
    }

    @Test func topBackgroundRaises() {
        #expect(ClickAction.decide(for: item(windows: [win("w", focused: true)]), isHidden: false) == .raise(windowID: "w"))
        #expect(ClickAction.decide(for: item(frontmost: true, windows: [win("w")]), isHidden: false) == .raise(windowID: "w"))
    }

    @Test func multipleWindowsUseFocusedWindowAsTop() {
        let windows = [win("a"), win("b", focused: true), win("c")]
        #expect(ClickAction.decide(for: item(frontmost: true, windows: windows), isHidden: false) == .minimize(windowID: "b"))
        #expect(ClickAction.decide(for: item(frontmost: false, windows: windows), isHidden: false) == .raise(windowID: "b"))
    }

    @Test func multipleWindowsWithoutFocusUseFirstVisibleWindow() {
        let windows = [win("a", minimized: true), win("b"), win("c")]
        #expect(ClickAction.decide(for: item(frontmost: true, windows: windows), isHidden: false) == .raise(windowID: "b"))
    }

    @Test func allMinimizedRestoresFirst() {
        let windows = [win("a", minimized: true), win("b", minimized: true)]
        #expect(ClickAction.decide(for: item(windows: windows), isHidden: false) == .restore(windowID: "a"))
    }

    @Test func secondClickRestoresWindowMinimizedByClick() {
        let windows = [win("a", minimized: true), win("b", focused: true)]
        let result = ClickAction.decide(for: item(frontmost: true, windows: windows), isHidden: false, minimizedByClick: "a")
        #expect(result == .restore(windowID: "a"))
    }

    @Test func windowMinimizedByClickAlreadyRestoredFallsBack() {
        let windows = [win("a"), win("b", focused: true)]
        let result = ClickAction.decide(for: item(frontmost: true, windows: windows), isHidden: false, minimizedByClick: "a")
        #expect(result == .minimize(windowID: "b"))
    }

    @Test func windowMinimizedByClickGoneFallsBack() {
        let windows = [win("b", focused: true)]
        let result = ClickAction.decide(for: item(frontmost: true, windows: windows), isHidden: false, minimizedByClick: "a")
        #expect(result == .minimize(windowID: "b"))
    }

    @Test func hiddenAppUnhidesBeforeRestoringClickedWindow() {
        let windows = [win("a", minimized: true), win("b")]
        #expect(ClickAction.decide(for: item(windows: windows), isHidden: true, minimizedByClick: "a") == .unhide)
    }

    @Test func multipleWindowsNeverOpenPreview() {
        let result = ClickAction.decide(for: item(windows: [win("a"), win("b")]), isHidden: false)
        #expect(result == .raise(windowID: "a"))
    }
}
