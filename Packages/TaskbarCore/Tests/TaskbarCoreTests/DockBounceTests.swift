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

    /// 판독을 차례로 넣어 얻은 결과입니다.
    private func track(_ readings: [[CGFloat]]) -> [Set<Int>] {
        var tracker = DockBounceTracker<Int>()
        return readings.map { tracker.update(row($0)) }
    }

    private let still: [CGFloat] = [1122, 1122, 1122, 1122, 1122]
    private let shown: [CGFloat] = [1082, 1082, 1082, 1082, 1082]

    @Test func bounceIsReportedOnceDockIsKnownToBeStill() {
        #expect(track([still, [1122, 1085.1, 1122, 1122, 1122], still, still]) == [[], [], [1], []])
    }

    @Test func slidingDockReportsNothing() {
        #expect(track([still, [1105, 1105, 1103, 1103, 1103], shown, shown]) == [[], [], [], []])
    }

    @Test func slideStartingMidReadingReportsNothing() {
        #expect(track([still, [1122, 1122, 1122, 1119, 1119], shown, shown]) == [[], [], [], []])
    }

    @Test func missingDockResetsTracking() {
        #expect(track([still, [1122, 1085, 1122, 1122, 1122], [1122], still, still]) == [[], [], [], [], []])
    }
}
