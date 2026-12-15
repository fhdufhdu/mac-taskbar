/// 버튼을 왼쪽 클릭했을 때 할 일입니다.
public enum ClickAction: Equatable, Sendable {
    case launch
    case unhide
    /// 창이 없는 실행 중 앱의 숨김을 풀고 활성화한 뒤 reopen을 보냅니다.
    case reopen
    case raise(windowID: String)
    case minimize(windowID: String)
    case restore(windowID: String)

    /// 버튼 상태에서 클릭 동작을 정합니다. `isHidden`은 앱이 ⌘H로 숨겨진 상태인지입니다.
    /// 창이 여러 개여도 맨 위 창 하나에 같은 규칙을 적용합니다. 맨 위 창은 포커스된 창, 없으면 최소화되지 않은 첫 창, 그것도 없으면 첫 창입니다.
    /// `minimizedByClick`은 이 버튼을 눌러 마지막으로 최소화한 창입니다. 그 창이 아직 최소화돼 있으면 다른 창보다 먼저 되살립니다.
    public static func decide(for item: TaskbarItem, isHidden: Bool, minimizedByClick: String? = nil) -> ClickAction {
        guard item.isRunning else { return .launch }
        let windows = item.windows
        if isHidden { return windows.isEmpty ? .reopen : .unhide }
        if let id = minimizedByClick, windows.contains(where: { $0.id == id && $0.isMinimized }) {
            return .restore(windowID: id)
        }
        guard let top = windows.first(where: \.isFocused) ?? windows.first(where: { !$0.isMinimized }) ?? windows.first else {
            return .reopen
        }
        if top.isMinimized { return .restore(windowID: top.id) }
        if item.isFrontmost && top.isFocused { return .minimize(windowID: top.id) }
        return .raise(windowID: top.id)
    }
}
