import CoreGraphics
import Testing
@testable import TaskbarCore

@Suite struct MenuMetricsTests {
    @Test func heightCountsRowsSeparatorsAndPadding() {
        let expected: CGFloat = 4 + 32 * 3 + 9 + 4
        #expect(MenuMetrics.bodyHeight(rows: 3, separators: 1) == expected)
    }

    @Test func widthHasMinimum() {
        #expect(MenuMetrics.bodyWidth(textWidth: 50) == 160)
    }

    @Test func widthFollowsShortText() {
        let expected: CGFloat = 12 + 16 + 12 + 150 + 12 + 8
        #expect(MenuMetrics.bodyWidth(textWidth: 150) == expected)
    }

    @Test func widthHasMaximum() {
        #expect(MenuMetrics.bodyWidth(textWidth: 320) == 380)
        #expect(MenuMetrics.bodyWidth(textWidth: 600) == 380)
    }

    @Test func widthGrowsWithText() {
        let expected: CGFloat = 12 + 16 + 12 + 300 + 12 + 8
        #expect(MenuMetrics.bodyWidth(textWidth: 300) == expected)
    }

    @Test func widthRoundsUp() {
        #expect(MenuMetrics.bodyWidth(textWidth: 300.2) == 361)
    }
}
