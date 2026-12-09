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

/// 이름표에 쓰는 문구입니다.
enum TooltipText {
    /// 휴지통 폴더의 항목 수를 읽습니다. 읽을 수 없으면 "휴지통"만 돌려줍니다.
    static func trash() -> String {
        let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return "휴지통" }
        let count = names.filter { $0 != ".DS_Store" }.count
        return count == 0 ? "휴지통 — 비어 있음" : "휴지통 — 항목 \(count)개"
    }
}
