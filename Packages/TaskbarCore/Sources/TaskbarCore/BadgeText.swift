import Foundation

/// 배지를 그리는 방식입니다.
public enum BadgeDisplay: Equatable, Sendable {
    case none
    case dot
    case text(String)
}

/// 독 배지 문자열을 화면에 그릴 모양으로 바꿉니다.
public enum BadgeText {
    private static let maxNumber = 99

    /// `nil`은 배지 없음, 빈 문자열과 "•"는 점, 99보다 큰 숫자는 "99+", 그 밖의 문자열은 그대로 보입니다.
    public static func display(_ raw: String?) -> BadgeDisplay {
        guard let raw else { return .none }
        if raw.isEmpty || raw == "•" { return .dot }
        if let number = Int(raw), number > maxNumber { return .text("\(maxNumber)+") }
        return .text(raw)
    }
}
