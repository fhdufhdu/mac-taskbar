/// 버튼을 왼쪽 클릭했을 때 할 일입니다.
public enum ClickAction: Equatable, Sendable {
    case launch
    case unhide
    case raise(windowID: String)
    case minimize(windowID: String)
    case restore(windowID: String)
    case showWindows
    case activateApp

    /// 버튼 상태에서 클릭 동작을 정합니다. `isHidden`은 앱이 ⌘H로 숨겨진 상태인지입니다.
    public static func decide(for item: TaskbarItem, isHidden: Bool) -> ClickAction {
        guard item.isRunning else { return .launch }
        if isHidden { return .unhide }
        switch item.windows.count {
        case 0:
            return .activateApp
        case 1:
            let window = item.windows[0]
            if window.isMinimized { return .restore(windowID: window.id) }
            if item.isFrontmost && window.isFocused { return .minimize(windowID: window.id) }
            return .raise(windowID: window.id)
        default:
            return .showWindows
        }
    }
}
