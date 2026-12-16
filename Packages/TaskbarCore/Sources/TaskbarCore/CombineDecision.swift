import CoreGraphics

/// 창 단추를 앱 단추로 합칠지 정한다.
public enum CombineDecision {
    /// `splitWidth`는 창마다 단추를 나눴을 때 전체 레이블 폭의 합, `available`은 단추가 쓸 수 있는 폭이다.
    /// `whenFull`에서 직전에 합친 상태였으면 `margin`만큼 여유가 있어야 다시 나눈다.
    public static func shouldCombine(
        mode: CombineButtons, splitWidth: CGFloat, available: CGFloat, previouslyCombined: Bool, margin: CGFloat
    ) -> Bool {
        switch mode {
        case .always: true
        case .never: false
        case .whenFull: splitWidth + (previouslyCombined ? margin : 0) > available
        }
    }
}
