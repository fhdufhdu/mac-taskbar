import Testing
@testable import TaskbarCore

@Suite struct TaskbarFocusTests {
    @Test func moveClampsAtEnds() {
        #expect(TaskbarFocus.moved(from: 0, by: -1, count: 3) == 0)
        #expect(TaskbarFocus.moved(from: 2, by: 1, count: 3) == 2)
        #expect(TaskbarFocus.moved(from: 1, by: 1, count: 3) == 2)
    }

    @Test func moveFromNoFocusStartsAtEnd() {
        #expect(TaskbarFocus.moved(from: nil, by: 1, count: 3) == 0)
        #expect(TaskbarFocus.moved(from: nil, by: -1, count: 3) == 2)
        #expect(TaskbarFocus.moved(from: nil, by: 1, count: 0) == nil)
    }

    @Test func restoredKeepsSameID() {
        #expect(TaskbarFocus.restored(id: "b", in: ["a", "b", "c"], previousIndex: 0) == "b")
    }

    @Test func restoredFallsBackToPreviousIndex() {
        #expect(TaskbarFocus.restored(id: "x", in: ["a", "b", "c"], previousIndex: 1) == "b")
        #expect(TaskbarFocus.restored(id: "x", in: ["a", "b"], previousIndex: 5) == "b")
        #expect(TaskbarFocus.restored(id: nil, in: [], previousIndex: 0) == nil)
    }

    private func item(
        name: String = "메모", label: String = "메모", running: Bool = true, front: Bool = false, badge: String? = nil
    ) -> TaskbarItem {
        TaskbarItem(id: "x", name: name, label: label, isPinned: true, isRunning: running, isFrontmost: front, windows: [], badge: badge)
    }

    @Test func labelCombinesState() {
        #expect(item().accessibilityLabel == "메모")
        #expect(item(label: "제목 없음").accessibilityLabel == "메모, 제목 없음")
        #expect(item(label: "제목 없음", front: true, badge: "3").accessibilityLabel == "메모, 제목 없음, 맨 앞, 알림 3개")
        #expect(item(badge: "150").accessibilityLabel == "메모, 알림 99개 이상")
        #expect(item(badge: "").accessibilityLabel == "메모, 알림 있음")
        #expect(item(running: false).accessibilityLabel == "메모, 실행 안 함")
    }
}
