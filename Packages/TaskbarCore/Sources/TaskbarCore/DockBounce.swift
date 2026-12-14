import CoreGraphics

/// 진짜 Dock에서 튀어 오르는(주의를 요청하는) 항목을 항목 위치로 찾습니다.
/// Dock 항목은 한 줄로 놓여 가로 Dock이면 위쪽 좌표가, 세로 Dock이면 왼쪽 좌표가 모두 같습니다.
/// 튀어 오르는 항목만 이 좌표가 나머지와 달라집니다.
public enum DockBounce {
    /// 제자리와 이만큼(pt) 넘게 떨어지면 튀어 오르는 중으로 봅니다.
    public static let threshold: CGFloat = 2

    /// `frames`에서 튀어 오르는 중인 항목의 키입니다. 항목이 3개보다 적으면 제자리를 정할 수 없어 빈 집합입니다.
    public static func bouncing<ID: Hashable>(_ frames: [ID: CGRect]) -> Set<ID> {
        guard let line = restLine(frames) else { return [] }
        var result: Set<ID> = []
        for (id, frame) in frames where abs((line.isHorizontal ? frame.minY : frame.minX) - line.rest) > threshold {
            result.insert(id)
        }
        return result
    }

    /// 항목 대부분이 놓인 줄의 좌표와 방향입니다. 항목이 3개보다 적으면 nil입니다.
    fileprivate static func restLine<ID>(_ frames: [ID: CGRect]) -> (rest: CGFloat, isHorizontal: Bool)? {
        guard frames.count >= 3 else { return nil }
        let (restY, sharedY) = mostCommon(frames.values.map(\.minY))
        let (restX, sharedX) = mostCommon(frames.values.map(\.minX))
        let isHorizontal = sharedY >= sharedX
        return (isHorizontal ? restY : restX, isHorizontal)
    }

    /// 1pt 단위로 반올림한 값 가운데 가장 많이 나온 값과 그 횟수입니다.
    private static func mostCommon(_ values: [CGFloat]) -> (value: CGFloat, count: Int) {
        var counts: [CGFloat: Int] = [:]
        for value in values { counts[value.rounded(), default: 0] += 1 }
        var best: (value: CGFloat, count: Int) = (0, 0)
        for (value, count) in counts where count > best.count || (count == best.count && value < best.value) {
            best = (value, count)
        }
        return best
    }
}

/// 이어지는 판독을 견주어 Dock이 제자리에 멈춰 있을 때 튀어 오른 항목만 골라냅니다.
/// Dock 전체가 나타나거나 사라질 때는 항목이 차례로 따라 움직이고, 한 번의 판독 도중에 움직이기 시작하기도 합니다.
/// 그래서 앞뒤 판독에서 제자리가 같은 판독만 믿으며, 튀어 오른 항목은 다음 판독 때 나옵니다.
public struct DockBounceTracker<ID: Hashable & Sendable>: Sendable {
    private var rest: CGFloat?
    private var candidates: Set<ID> = []

    public init() {}

    /// 새 판독을 받아, 직전 판독에서 튀어 오른 것으로 확인된 항목을 돌려줍니다.
    public mutating func update(_ frames: [ID: CGRect]) -> Set<ID> {
        let newRest = DockBounce.restLine(frames)?.rest
        guard let rest, let newRest, abs(newRest - rest) <= DockBounce.threshold else {
            rest = newRest
            candidates = []
            return []
        }
        let confirmed = candidates
        self.rest = newRest
        candidates = DockBounce.bouncing(frames)
        return confirmed
    }
}
