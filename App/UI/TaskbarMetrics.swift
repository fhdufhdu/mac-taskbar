import AppKit
import TaskbarCore

/// 작업표시줄 안에서 DesignTokens에 없는 치수입니다. 값은 design/project/README.md와 tokens.json의 `type` 글자 스타일에서 옵니다.
enum TaskbarMetrics {
    /// 종료 중인 앱 아이콘의 불투명도입니다. 이름표 글자는 흐리게 하지 않아 대비를 지킵니다.
    static let quittingIconOpacity: Double = 0.4

    /// 버튼을 누른 채 이 거리 이상 움직이면 클릭이 아니라 끌기로 봅니다(DragReorder).
    static let dragStartDistance: CGFloat = 4

    /// 끄는 버튼을 띄우는 높이입니다(DragReorder).
    static let dragLift: CGFloat = 4

    /// 구분선. 작은 단추 모드에서도 같은 크기입니다.
    static let dividerHeight: CGFloat = 24

    /// `caption` 글자 스타일(12pt)입니다.
    static let captionFontSize: CGFloat = 12
    static var captionFont: NSFont { NSFont.systemFont(ofSize: captionFontSize) }

    /// `body` 글자 스타일(14pt)입니다.
    static let bodyFontSize: CGFloat = 14

    /// `badge` 글자 스타일(10pt Bold)과 작은 단추 모드의 8pt Bold입니다.
    static let badgeFontSize: CGFloat = 10
    static let badgeFontSizeCompact: CGFloat = 8
    static let badgeSizeCompact: CGFloat = 12
    static let badgePaddingX: CGFloat = 4
    static let badgePaddingXCompact: CGFloat = 3
    static let badgeRing: CGFloat = 2
    static let badgeRingCompact: CGFloat = 1
    static let badgeDotSize: CGFloat = 8

    /// tokens.json `shadow` 그룹의 그림자입니다. `blur`는 CSS 흐림 반지름이고 알파는 라이트·다크 순서입니다.
    struct Shadow {
        let offsetY: CGFloat
        let blur: CGFloat
        let lightAlpha: CGFloat
        let darkAlpha: CGFloat
    }

    static let shadowFlyout = Shadow(offsetY: 8, blur: 16, lightAlpha: 0.14, darkAlpha: 0.26)
    static let shadowTooltip = Shadow(offsetY: 4, blur: 8, lightAlpha: 0.14, darkAlpha: 0.26)

    /// 툴팁 안쪽 여백(Tooltip/README.md): 세로 6pt, 가로는 `space8`입니다.
    static let tooltipPaddingY: CGFloat = 6
}
