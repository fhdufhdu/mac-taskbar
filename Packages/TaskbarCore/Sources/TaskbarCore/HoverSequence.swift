import Foundation

/// 호버로 플라이아웃을 여는 순서를 정하는 상태입니다. 열기 예약(`pending`) 하나만 기억하고,
/// 열려 있는 플라이아웃의 owner는 호출하는 쪽이 넘깁니다. 예약 시간이 0이어도 늦게 도착한 이전 예약이 새 예약을 덮지 않습니다.
public struct HoverSequence: Equatable, Sendable {
    public private(set) var pending: String?

    public init() {}

    public enum Enter: Equatable, Sendable {
        /// 같은 owner의 플라이아웃이 이미 열려 있습니다. 닫기 예약만 취소합니다.
        case keepOpen
        /// 열기를 예약합니다. `closingOpen`이면 다른 owner의 열린 플라이아웃을 먼저 닫습니다.
        case schedule(closingOpen: Bool)
    }

    public struct Exit: Equatable, Sendable {
        public var cancelsPending: Bool
        public var schedulesClose: Bool
    }

    /// 포인터가 `owner` 버튼에 들어왔을 때 부릅니다.
    public mutating func enter(_ owner: String, open: String?) -> Enter {
        if open == owner {
            pending = nil
            return .keepOpen
        }
        pending = owner
        return .schedule(closingOpen: open != nil)
    }

    /// 포인터가 `owner` 버튼을 떠났을 때 부릅니다.
    public mutating func exit(_ owner: String, open: String?) -> Exit {
        let cancels = pending == owner
        if cancels { pending = nil }
        return Exit(cancelsPending: cancels, schedulesClose: open == owner)
    }

    /// 예약 시간이 지났을 때 부릅니다. 지금도 `owner`의 예약이면 true를 돌려주고 예약을 비웁니다.
    public mutating func fire(_ owner: String) -> Bool {
        guard pending == owner else { return false }
        pending = nil
        return true
    }

    /// 예약을 모두 지웁니다.
    public mutating func cancel() { pending = nil }
}
