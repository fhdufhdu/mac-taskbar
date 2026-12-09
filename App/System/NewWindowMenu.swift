import ApplicationServices
import TaskbarCore

/// 앱 메뉴 막대에서 "새 창"에 해당하는 ⌘N 메뉴 항목을 찾습니다.
enum NewWindowMenu {
    /// 이 시간이 지나면 찾기를 멈춥니다.
    private static let searchLimit = Duration.milliseconds(300)

    /// `pid` 앱의 메뉴 막대를 앞 메뉴부터 훑어 ⌘N 항목 요소를 돌려줍니다. 찾지 못하거나 시간을 넘기면 nil입니다.
    /// 손쉬운 사용 권한이 없거나 앱이 응답하지 않으면 nil입니다. 메인 액터에서 짧게 막힐 수 있습니다.
    static func find(pid: Int32) -> AXElement? {
        let start = ContinuousClock.now
        func timedOut() -> Bool { ContinuousClock.now - start > searchLimit }
        guard AccessibilityPermission.isGranted,
              let menuBar = AXElement(application: pid).element(kAXMenuBarAttribute) else { return nil }
        // 첫 메뉴는 Apple 메뉴라 건너뜁니다.
        for barItem in menuBar.elements(kAXChildrenAttribute).dropFirst() {
            guard !timedOut(), let menu = barItem.elements(kAXChildrenAttribute).first else { return nil }
            let items = menu.elements(kAXChildrenAttribute)
            let candidates = items.map { timedOut() ? MenuItemCandidate(title: "", cmdChar: nil, cmdModifiers: nil, isEnabled: false) : candidate($0) }
            if let index = NewWindowMenuItem.pick(from: candidates) { return items[index] }
        }
        return nil
    }

    /// 단축키가 없는 항목은 다른 속성을 읽지 않습니다.
    private static func candidate(_ item: AXElement) -> MenuItemCandidate {
        guard case .value(let key) = item.status(kAXMenuItemCmdCharAttribute) else {
            return MenuItemCandidate(title: "", cmdChar: nil, cmdModifiers: nil, isEnabled: false)
        }
        return MenuItemCandidate(
            title: item.attribute(kAXTitleAttribute) ?? "",
            cmdChar: key,
            cmdModifiers: item.attribute(kAXMenuItemCmdModifiersAttribute),
            isEnabled: item.attribute(kAXEnabledAttribute) ?? false)
    }
}
