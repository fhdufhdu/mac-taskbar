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

    /// Dock이 제자리에 멈춰 있을 때만 튀어 오르는 항목을 찾습니다.
    /// 숨어 있던 Dock이 나타나거나 사라지는 동안에는 항목이 차례로 따라 움직여 튀어 오르는 것처럼 보이므로,
    /// 제자리가 `previousRest`(직전 판독의 `rest`)와 다르거나 직전 판독이 없으면 빈 집합입니다.
    /// `rest`는 이번 판독의 제자리로, 다음 판독에 넘깁니다. 항목이 3개보다 적으면 nil입니다.
    public static func settledBouncing<ID: Hashable>(
        _ frames: [ID: CGRect], previousRest: CGFloat?
    ) -> (bouncing: Set<ID>, rest: CGFloat?) {
        guard let rest = restLine(frames)?.rest else { return ([], nil) }
        guard let previousRest, abs(rest - previousRest) <= threshold else { return ([], rest) }
        return (bouncing(frames), rest)
    }

    /// 항목 대부분이 놓인 줄의 좌표와 방향입니다. 항목이 3개보다 적으면 nil입니다.
    private static func restLine<ID>(_ frames: [ID: CGRect]) -> (rest: CGFloat, isHorizontal: Bool)? {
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
