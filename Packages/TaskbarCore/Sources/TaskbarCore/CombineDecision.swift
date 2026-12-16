import CoreGraphics

/// 창 단추를 앱 단추로 합칠지, 합친 단추의 레이블을 숨길지 정한다.
public enum CombineDecision {
    public struct Result: Equatable, Sendable {
        public var combine: Bool
        public var hideLabels: Bool

        public init(combine: Bool, hideLabels: Bool) {
            self.combine = combine
            self.hideLabels = hideLabels
        }
    }

    /// `splitWidth`는 창마다 단추를 나눠 레이블을 달았을 때 단추 전체의 폭, `combinedWidth`는 합쳐서 레이블을 달았을 때 단추 전체의 폭,
    /// `available`은 단추가 쓸 수 있는 폭이다.
    /// `always`는 합치고 레이블을 숨기며 `never`는 둘 다 하지 않는다.
    /// `whenFull`은 나눈 폭이 넘치면 합치고, 합친 폭도 넘치면 레이블을 숨긴다. 레이블은 합쳤을 때만 숨긴다.
    /// `whenFull`에서 `previous`의 각 단계가 켜져 있었으면 `margin`만큼 여유가 있어야 그 단계를 푼다.
    public static func decide(
        mode: CombineButtons, splitWidth: CGFloat, combinedWidth: CGFloat, available: CGFloat, previous: Result,
        margin: CGFloat
    ) -> Result {
        switch mode {
        case .always:
            return Result(combine: true, hideLabels: true)
        case .never:
            return Result(combine: false, hideLabels: false)
        case .whenFull:
            let combine = splitWidth + (previous.combine ? margin : 0) > available
            let hideLabels = combine && combinedWidth + (previous.hideLabels ? margin : 0) > available
            return Result(combine: combine, hideLabels: hideLabels)
        }
    }
}
