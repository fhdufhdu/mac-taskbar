import AppKit
import TaskbarCore

/// 이름표 내용입니다. 글자 `caption`, 안쪽 여백 세로 6pt × 가로 `space8`입니다. 재질은 `FlyoutController`가 입힙니다.
final class TooltipView: NSView {
    /// `maxWidth`는 안쪽 여백을 뺀 글자 폭의 상한이며, 넘치면 끝을 줄입니다.
    init(text: String, maxWidth: CGFloat) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: text)
        label.font = TaskbarMetrics.captionFont
        label.textColor = Theme.color(DesignTokens.textPrimary)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: DesignTokens.space8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -DesignTokens.space8),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: maxWidth),
            label.topAnchor.constraint(equalTo: topAnchor, constant: TaskbarMetrics.tooltipPaddingY),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -TaskbarMetrics.tooltipPaddingY),
        ])
    }

    /// 화면 안(좌우 `FlyoutPlacement` 여백)에 들어가는 글자 폭의 최댓값입니다.
    static func maxLabelWidth(on screen: NSScreen) -> CGFloat {
        screen.frame.width - 2 * FlyoutPlacement.defaultMargin - 2 * DesignTokens.space8
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
