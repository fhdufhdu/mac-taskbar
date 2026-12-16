import CoreGraphics
import Testing
@testable import TaskbarCore

struct CombineDecisionTests {
    private func decide(
        _ mode: CombineButtons, split: CGFloat = 500, combined: CGFloat = 300, available: CGFloat = 1000,
        previous: CombineDecision.Result = .init(combine: false, hideLabels: false), margin: CGFloat = 40
    ) -> CombineDecision.Result {
        CombineDecision.decide(
            mode: mode, splitWidth: split, combinedWidth: combined, available: available, previous: previous,
            margin: margin)
    }

    @Test func alwaysCombinesAndHidesLabels() {
        #expect(decide(.always, split: 10, combined: 10) == .init(combine: true, hideLabels: true))
    }

    @Test func neverKeepsEverything() {
        #expect(decide(.never, split: 5000, combined: 5000) == .init(combine: false, hideLabels: false))
    }

    @Test func whenFullKeepsSplitWhenItFits() {
        #expect(decide(.whenFull, split: 1000, combined: 2000, available: 1000) == .init(combine: false, hideLabels: false))
    }

    @Test func whenFullCombinesKeepingLabelsWhenCombinedFits() {
        #expect(decide(.whenFull, split: 1001, combined: 1000, available: 1000) == .init(combine: true, hideLabels: false))
    }

    @Test func whenFullHidesLabelsWhenCombinedOverflows() {
        #expect(decide(.whenFull, split: 2000, combined: 1001, available: 1000) == .init(combine: true, hideLabels: true))
    }

    @Test func combineHysteresis() {
        // 직전에 합쳤으면 여유가 margin(40) 이상일 때만 나눈다.
        let combined = CombineDecision.Result(combine: true, hideLabels: false)
        #expect(decide(.whenFull, split: 961, combined: 300, previous: combined).combine)
        #expect(!decide(.whenFull, split: 960, combined: 300, previous: combined).combine)
        #expect(!decide(.whenFull, split: 961, combined: 300).combine)
    }

    @Test func hideLabelsHysteresis() {
        // 직전에 레이블을 숨겼으면 합친 목록에 margin만큼 여유가 있어야 레이블을 다시 보인다.
        let hidden = CombineDecision.Result(combine: true, hideLabels: true)
        #expect(decide(.whenFull, split: 2000, combined: 961, previous: hidden).hideLabels)
        #expect(!decide(.whenFull, split: 2000, combined: 960, previous: hidden).hideLabels)
        #expect(!decide(.whenFull, split: 2000, combined: 961, previous: .init(combine: true, hideLabels: false)).hideLabels)
    }
}
