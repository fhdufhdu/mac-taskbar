import CoreGraphics

/// 우클릭 메뉴의 치수입니다. 항목은 왼쪽 슬롯(체크, 글리프), 글자, 오른쪽 보조 글자 순서로 놓입니다.
public enum MenuMetrics {
    /// 왼쪽 슬롯(체크, 고정 글리프)의 너비입니다.
    public static let leadingSlotWidth: CGFloat = 16
    /// 구분선 줄의 높이입니다. 선 두께 1pt에 위아래 여백 `space4`가 붙습니다.
    public static let separatorHeight: CGFloat = 1 + 2 * DesignTokens.space4

    /// 항목 `rows`줄과 구분선 `separators`줄을 담는 메뉴 높이입니다.
    public static func bodyHeight(rows: Int, separators: Int) -> CGFloat {
        2 * DesignTokens.space4 + CGFloat(rows) * DesignTokens.menuItemHeight + CGFloat(separators) * separatorHeight
    }

    /// 가장 긴 항목(보조 글자와 하위 메뉴 화살표 포함)의 글자 폭이 `textWidth`일 때의 메뉴 너비입니다.
    /// `menuMinWidth`와 `menuMaxWidth` 사이로 맞추고, 최대 너비를 넘는 제목은 말줄임으로 줄입니다.
    public static func bodyWidth(textWidth: CGFloat) -> CGFloat {
        let content = DesignTokens.space12 + leadingSlotWidth + DesignTokens.space12 + textWidth + DesignTokens.space12
        let width = (content + 2 * DesignTokens.space4).rounded(.up)
        return min(DesignTokens.menuMaxWidth, max(DesignTokens.menuMinWidth, width))
    }
}
