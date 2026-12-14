import CoreGraphics
import Testing
@testable import TaskbarCore

@Suite struct DockBounceTests {
    private func row(_ ys: [CGFloat]) -> [Int: CGRect] {
        Dictionary(uniqueKeysWithValues: ys.enumerated().map { index, y in
            (index, CGRect(x: CGFloat(index) * 18, y: y, width: 18, height: 30))
        })
    }

    @Test func restingDockHasNoBounce() {
        #expect(DockBounce.bouncing(row([1122, 1122, 1122, 1122])).isEmpty)
    }

    @Test func findsBouncingItemInBottomDock() {
        #expect(DockBounce.bouncing(row([1122, 1085.1, 1122, 1122])) == [1])
    }

    @Test func ignoresSubpointJitter() {
        #expect(DockBounce.bouncing(row([1122, 1121.2, 1122, 1122])).isEmpty)
    }

    @Test func findsBouncingItemInSideDock() {
        let frames: [Int: CGRect] = [
            0: CGRect(x: 0, y: 100, width: 30, height: 18),
            1: CGRect(x: 0, y: 118, width: 30, height: 18),
            2: CGRect(x: 24, y: 136, width: 30, height: 18),
            3: CGRect(x: 0, y: 154, width: 30, height: 18),
        ]
        #expect(DockBounce.bouncing(frames) == [2])
    }

    @Test func tooFewItemsIsEmpty() {
        #expect(DockBounce.bouncing(row([1122, 1085])).isEmpty)
    }

    @Test func settledDockReportsBounce() {
        let result = DockBounce.settledBouncing(row([1122, 1085.1, 1122, 1122]), previousRest: 1122)
        #expect(result.bouncing == [1])
        #expect(result.rest == 1122)
    }

    @Test func movingDockReportsNothing() {
        // 숨어 있던 독이 올라오는 중에는 아이콘이 순서대로 따라 올라와 높이가 갈립니다.
        let result = DockBounce.settledBouncing(row([1105, 1105, 1103, 1103, 1103]), previousRest: 1122)
        #expect(result.bouncing.isEmpty)
        #expect(result.rest == 1103)
    }

    @Test func firstReadingReportsNothing() {
        let result = DockBounce.settledBouncing(row([1122, 1085.1, 1122, 1122]), previousRest: nil)
        #expect(result.bouncing.isEmpty)
        #expect(result.rest == 1122)
    }

    @Test func subpointRestJitterCountsAsSettled() {
        let result = DockBounce.settledBouncing(row([1122, 1085.1, 1122, 1122]), previousRest: 1121)
        #expect(result.bouncing == [1])
    }

    @Test func tooFewItemsHasNoRest() {
        let result = DockBounce.settledBouncing(row([1122, 1085]), previousRest: 1122)
        #expect(result.bouncing.isEmpty)
        #expect(result.rest == nil)
    }
}
