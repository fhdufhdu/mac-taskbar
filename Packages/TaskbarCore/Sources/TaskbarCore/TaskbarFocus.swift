import Foundation

/// 작업표시줄 안의 키보드 포커스 이동 규칙입니다. 앱 버튼들과 휴지통이 한 줄로 이어진 목록을 가정합니다.
public enum TaskbarFocus {
    /// `current`에서 `delta`칸 옮긴 위치입니다. 양 끝을 넘으면 끝에서 멈추고, 아직 포커스가 없으면 이동 방향의 끝에서 시작합니다.
    public static func moved(from current: Int?, by delta: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let current else { return delta >= 0 ? 0 : count - 1 }
        return min(max(current + delta, 0), count - 1)
    }

    /// 목록이 바뀐 뒤에도 같은 항목에 포커스를 둡니다. 항목이 사라졌으면 `previousIndex` 자리(범위를 넘으면 마지막)의 항목으로 옮깁니다.
    public static func restored(id: String?, in ids: [String], previousIndex: Int?) -> String? {
        guard !ids.isEmpty else { return nil }
        if let id, ids.contains(id) { return id }
        return ids[min(max(previousIndex ?? 0, 0), ids.count - 1)]
    }
}

extension TaskbarItem {
    /// 보조 기술이 읽는 레이블입니다. "앱 이름, 창 제목" 뒤에 "맨 앞", "알림 N개", "실행 안 함"이 상태대로 붙습니다.
    public var accessibilityLabel: String {
        var parts = [name]
        if isRunning, label != name { parts.append(label) }
        if isFrontmost { parts.append("맨 앞") }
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
