/// 앱 메뉴 막대에서 읽은 메뉴 항목 하나입니다. 읽지 못한 값은 nil입니다.
public struct MenuItemCandidate: Sendable, Equatable {
    public let title: String
    public let cmdChar: String?
    public let cmdModifiers: Int?
    public let isEnabled: Bool

    public init(title: String, cmdChar: String?, cmdModifiers: Int?, isEnabled: Bool) {
        self.title = title
        self.cmdChar = cmdChar
        self.cmdModifiers = cmdModifiers
        self.isEnabled = isEnabled
    }
}

/// "새 창"으로 쓸 앱 메뉴 항목을 고릅니다.
public enum NewWindowMenuItem {
    /// 단축키가 ⌘N 하나뿐(수식키가 ⌘만)이고 제목이 있으며 활성인 첫 항목의 인덱스입니다. 없으면 nil입니다.
    public static func pick(from items: [MenuItemCandidate]) -> Int? {
        items.firstIndex { item in
            item.cmdChar?.uppercased() == "N" && item.cmdModifiers == 0 && item.isEnabled && !item.title.isEmpty
        }
    }
}
