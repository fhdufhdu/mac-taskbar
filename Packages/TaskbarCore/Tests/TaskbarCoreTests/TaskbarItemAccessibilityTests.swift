import Testing
@testable import TaskbarCore

@Suite struct TaskbarItemAccessibilityTests {
    private func item(
        name: String = "메모", label: String = "메모", running: Bool = true, front: Bool = false, badge: String? = nil,
        attention: Bool = false
    ) -> TaskbarItem {
        TaskbarItem(
            id: "x", name: name, label: label, isPinned: true, isRunning: running, isFrontmost: front, windows: [],
            badge: badge, needsAttention: attention)
    }

    @Test func labelCombinesState() {
        #expect(item().accessibilityLabel == "메모")
        #expect(item(label: "제목 없음").accessibilityLabel == "메모, 제목 없음")
        #expect(item(label: "제목 없음", front: true, badge: "3").accessibilityLabel == "메모, 제목 없음, 맨 앞, 알림 3개")
        #expect(item(badge: "150").accessibilityLabel == "메모, 알림 99개 이상")
        #expect(item(badge: "").accessibilityLabel == "메모, 알림 있음")
        #expect(item(running: false).accessibilityLabel == "메모, 실행 안 함")
        #expect(item(badge: "2", attention: true).accessibilityLabel == "메모, 주의 필요, 알림 2개")
    }

    @Test func windowButtonAccessibilityLabel() {
        func windowButton(title: String, front: Bool = false, badge: String? = nil) -> TaskbarItem {
            TaskbarItem(
                id: "app#w1", name: "메모", label: title, isPinned: true, isRunning: true, isFrontmost: front,
                windows: [], badge: badge, needsAttention: false, appID: "app", windowID: "w1")
        }
        #expect(windowButton(title: "회의록").accessibilityLabel == "메모, 회의록")
        #expect(windowButton(title: "  회의록 \n").accessibilityLabel == "메모, 회의록")
        #expect(windowButton(title: "회의록", front: true, badge: "2").accessibilityLabel == "메모, 회의록, 맨 앞, 알림 2개")
        #expect(windowButton(title: "메모").accessibilityLabel == "메모")
    }
}
