import Testing
@testable import TaskbarCore

struct NewWindowMenuItemTests {
    private func candidate(_ title: String, key: String?, modifiers: Int? = 0, enabled: Bool = true) -> MenuItemCandidate {
        MenuItemCandidate(title: title, cmdChar: key, cmdModifiers: modifiers, isEnabled: enabled)
    }

    @Test func picksCommandNItem() {
        let items = [candidate("새 탭", key: "T"), candidate("새 윈도우", key: "N"), candidate("열기", key: "O")]
        #expect(NewWindowMenuItem.pick(from: items) == 1)
    }

    @Test func matchesLowercaseKey() {
        #expect(NewWindowMenuItem.pick(from: [candidate("새 문서", key: "n")]) == 0)
    }

    @Test func skipsOtherModifiers() {
        let items = [candidate("새 비공개 윈도우", key: "N", modifiers: 1), candidate("새 윈도우", key: "N", modifiers: 0)]
        #expect(NewWindowMenuItem.pick(from: items) == 1)
    }

    @Test func skipsDisabledAndTitleless() {
        let items = [candidate("새 윈도우", key: "N", enabled: false), candidate("", key: "N")]
        #expect(NewWindowMenuItem.pick(from: items) == nil)
    }

    @Test func noMatchReturnsNil() {
        #expect(NewWindowMenuItem.pick(from: [candidate("열기", key: "O"), candidate("구분", key: nil)]) == nil)
        #expect(NewWindowMenuItem.pick(from: []) == nil)
    }

    @Test func unreadableModifiersAreRejected() {
        #expect(NewWindowMenuItem.pick(from: [candidate("새 윈도우", key: "N", modifiers: nil)]) == nil)
    }
}
