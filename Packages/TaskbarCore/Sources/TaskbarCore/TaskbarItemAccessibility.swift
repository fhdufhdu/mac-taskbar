import Foundation

extension TaskbarItem {
    /// 보조 기술이 읽는 레이블입니다. "앱 이름, 창 제목" 뒤에 "맨 앞", "주의 필요", "알림 N개", "실행 안 함"이 상태대로 붙습니다.
    public var accessibilityLabel: String {
        var parts = [name]
        let title = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if isRunning, title != name, !title.isEmpty { parts.append(title) }
        if isFrontmost { parts.append("맨 앞") }
        if needsAttention { parts.append("주의 필요") }
        switch BadgeText.display(badge) {
        case .none: break
        case .dot: parts.append("알림 있음")
        case .text("99+"): parts.append("알림 99개 이상")
        case .text(let text): parts.append(Int(text).map { "알림 \($0)개" } ?? "알림 \(text)")
        }
        if !isRunning { parts.append("실행 안 함") }
        return parts.joined(separator: ", ")
    }

    /// 보조 기술이 읽는 값입니다. 창이 둘 이상이면 "창 N개", 종료를 기다리면 "종료 중"이 붙고, 둘 다 아니면 비어 있습니다.
    public func accessibilityValue(isQuitting: Bool) -> String {
        var parts: [String] = []
        if windows.count >= 2 { parts.append("창 \(windows.count)개") }
        if isQuitting { parts.append("종료 중") }
        return parts.joined(separator: ", ")
    }
}
