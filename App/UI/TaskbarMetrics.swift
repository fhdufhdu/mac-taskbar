import AppKit
import SwiftUI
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

    /// 버튼 배경 카드의 테두리 두께와, 테두리 안쪽 채움의 모서리 반지름입니다.
    static let cardStrokeWidth: CGFloat = 1
    static let cardFillRadius = DesignTokens.radiusSm - cardStrokeWidth

    /// 실행 표시 막대와 버튼 아래 가장자리 사이 거리입니다. 막대 아래 끝이 카드 채움의 아래 끝과 같습니다.
    static let indicatorBottomInset = cardStrokeWidth

    /// 주의 표시 깜빡임 한 주기입니다. Windows 11 작업표시줄에서 잰 값으로, 빨강으로 바뀌기(0.2초), 빨강 유지(0.85초),
    /// 투명으로 바뀌기(0.4초), 투명 유지(0.25초) 순서입니다.
    static let attentionRise = 0.2
    static let attentionHold = 0.85
    static let attentionFall = 0.4
    static let attentionRest = 0.25

    /// `caption` 글자 스타일(12pt)입니다.
    static let captionFontSize: CGFloat = 12
    static var captionFont: NSFont { NSFont.systemFont(ofSize: captionFontSize) }

    /// `body` 글자 스타일(14pt)입니다.
    static let bodyFontSize: CGFloat = 14

    /// `badge` 글자 스타일(11pt Semibold)과 작은 단추 모드의 8pt Semibold입니다.
    static let badgeFontSize: CGFloat = 11
    static let badgeFontSizeCompact: CGFloat = 8
    static let badgeSizeCompact: CGFloat = 12
    static let badgePaddingX: CGFloat = 4
    static let badgePaddingXCompact: CGFloat = 3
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

extension TaskbarMetrics {
    /// macOS 앱 아이콘은 1024pt 캔버스 가운데 824pt 크기로 그려져 둘레가 비어 있습니다.
    /// 이 배율로 키워 그리면 눈에 보이는 아이콘 크기가 `iconSize`와 같아집니다.
    /// 이미지가 없는 최소화된 창의 썸네일 자리에 그리는 앱 아이콘 크기입니다.
    static let minimizedThumbIconSize: CGFloat = 48
    static let macIconScale: CGFloat = 1024 / 824
}

extension View {
    /// macOS 아이콘의 빈 둘레를 감안해 키워 그리고, 배치 크기는 `size`로 유지합니다.
    func macIconFrame(_ size: CGFloat) -> some View {
        let drawn = size * TaskbarMetrics.macIconScale
        return frame(width: drawn, height: drawn).frame(width: size, height: size)
    }
}
