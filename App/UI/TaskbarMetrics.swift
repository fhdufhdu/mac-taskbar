import AppKit
import TaskbarCore

/// 작업표시줄 안에서 DesignTokens에 없는 치수입니다. 값은 design/project/README.md와 tokens.json의 `type` 글자 스타일에서 옵니다.
enum TaskbarMetrics {
    /// 구분선. 작은 단추 모드에서도 같은 크기입니다.
    static let dividerWidth: CGFloat = 1
    static let dividerHeight: CGFloat = 24

    /// `caption` 글자 스타일(12pt)입니다.
    static let captionFontSize: CGFloat = 12
    static var captionFont: NSFont { NSFont.systemFont(ofSize: captionFontSize) }

    /// `badge` 글자 스타일(10pt Bold)과 작은 단추 모드의 8pt Bold입니다.
    static let badgeFontSize: CGFloat = 10
    static let badgeFontSizeCompact: CGFloat = 8
    static let badgeSizeCompact: CGFloat = 12
    static let badgePaddingX: CGFloat = 4
    static let badgePaddingXCompact: CGFloat = 3
    static let badgeRing: CGFloat = 2
    static let badgeRingCompact: CGFloat = 1
    static let badgeDotSize: CGFloat = 8
}
