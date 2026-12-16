import Testing
@testable import TaskbarCore

@Suite struct TaskbarItemCardsTests {
    private func item(windows count: Int, isRunning: Bool = true) -> TaskbarItem {
        TaskbarItem(
            id: "x", name: "메모", label: "메모", isPinned: true, isRunning: isRunning, isFrontmost: false,
            windows: (0..<count).map {
                WindowSummary(id: "\($0)", title: "", isMinimized: false, isFocused: false, frame: nil)
            },
            badge: nil)
    }

    @Test(arguments: [(0, 1), (1, 1), (2, 2), (3, 2)])
    func cardsWithBackground(windows: Int, cards: Int) {
        #expect(item(windows: windows).cardCount(hasBackground: true) == cards)
    }

    @Test func labelOnlyWhenRunningWithWindows() {
        #expect(item(windows: 1).showsLabel)
        #expect(item(windows: 2).showsLabel)
        #expect(!item(windows: 0).showsLabel)
        #expect(!item(windows: 0, isRunning: false).showsLabel)
    }

    @Test(arguments: 0...3)
    func noCardsWithoutBackground(windows: Int) {
        #expect(item(windows: windows).cardCount(hasBackground: false) == 0)
    }

    @Test func accessibilityValueReadsWindowCount() {
        #expect(item(windows: 0).accessibilityValue(isQuitting: false) == "")
        #expect(item(windows: 1).accessibilityValue(isQuitting: false) == "")
        #expect(item(windows: 3).accessibilityValue(isQuitting: false) == "창 3개")
        #expect(item(windows: 1).accessibilityValue(isQuitting: true) == "종료 중")
        #expect(item(windows: 2).accessibilityValue(isQuitting: true) == "창 2개, 종료 중")
    }
}
