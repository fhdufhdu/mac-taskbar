import CoreGraphics
import Testing
@testable import TaskbarCore

struct CombineDecisionTests {
    private func decide(
        _ mode: CombineButtons, split: CGFloat = 500, available: CGFloat = 1000, previous: Bool = false,
        margin: CGFloat = 40
    ) -> Bool {
        CombineDecision.shouldCombine(
            mode: mode, splitWidth: split, available: available, previouslyCombined: previous, margin: margin)
    }

    @Test func alwaysCombines() {
        #expect(decide(.always, split: 10))
    }

    @Test func neverSplits() {
        #expect(!decide(.never, split: 5000))
    }

    @Test func whenFullSplitsWhenFits() {
        #expect(!decide(.whenFull, split: 1000, available: 1000))
    }

    @Test func whenFullCombinesWhenOverflowing() {
        #expect(decide(.whenFull, split: 1001, available: 1000))
    }

    @Test func combineHysteresis() {
        // 직전에 합쳤으면 여유가 margin(40) 이상일 때만 나눈다.
        #expect(decide(.whenFull, split: 961, available: 1000, previous: true))
        #expect(!decide(.whenFull, split: 960, available: 1000, previous: true))
        #expect(!decide(.whenFull, split: 961, available: 1000, previous: false))
    }
}
