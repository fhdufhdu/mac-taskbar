import Foundation

extension TaskbarItem {
    /// 보조 기술이 읽는 레이블입니다. "앱 이름, 창 제목" 뒤에 "맨 앞", "주의 필요", "알림 N개", "실행 안 함"이 상태대로 붙습니다.
    public var accessibilityLabel: String {
        var parts = [name]
        if isRunning, label != name { parts.append(label) }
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
}
