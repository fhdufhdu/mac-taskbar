import AppKit
import TaskbarCore

/// 이름표 내용입니다. 글자 `caption`, 안쪽 여백 세로 6pt × 가로 `space8`입니다. 재질은 `FlyoutController`가 입힙니다.
final class TooltipView: NSView {
    init(text: String) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: text)
        label.font = TaskbarMetrics.captionFont
        label.textColor = Theme.color(DesignTokens.textPrimary)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: DesignTokens.space8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -DesignTokens.space8),
            label.topAnchor.constraint(equalTo: topAnchor, constant: TaskbarMetrics.tooltipPaddingY),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -TaskbarMetrics.tooltipPaddingY),
        ])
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
