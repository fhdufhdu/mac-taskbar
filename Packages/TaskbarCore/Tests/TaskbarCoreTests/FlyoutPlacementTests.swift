import CoreGraphics
import Testing
@testable import TaskbarCore

@Suite struct FlyoutPlacementTests {
    private let size = CGSize(width: 200, height: 100)
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func centeredAboveAnchor() {
        let anchor = CGRect(x: 100, y: 4, width: 44, height: 40)
        let frame = FlyoutPlacement.frame(size: size, anchor: anchor, barTop: 48, screenFrame: screen)
        #expect(frame == CGRect(x: 22, y: 60, width: 200, height: 100))
    }

    @Test func clampsLeft() {
        let anchor = CGRect(x: 0, y: 4, width: 44, height: 40)
        let frame = FlyoutPlacement.frame(size: size, anchor: anchor, barTop: 48, screenFrame: screen)
        #expect(frame.minX == 8)
    }

    @Test func clampsRight() {
        let anchor = CGRect(x: 1396, y: 4, width: 44, height: 40)
        let frame = FlyoutPlacement.frame(size: size, anchor: anchor, barTop: 48, screenFrame: screen)
        #expect(frame.maxX == 1432)
    }

    @Test func secondaryScreenOffset() {
        let second = CGRect(x: 1440, y: 0, width: 1440, height: 900)
        let centered = FlyoutPlacement.frame(
            size: size, anchor: CGRect(x: 1540, y: 4, width: 44, height: 40), barTop: 48, screenFrame: second)
        #expect(centered == CGRect(x: 1462, y: 60, width: 200, height: 100))
        let left = FlyoutPlacement.frame(
            size: size, anchor: CGRect(x: 1440, y: 4, width: 44, height: 40), barTop: 48, screenFrame: second)
        #expect(left.minX == 1448)
        let right = FlyoutPlacement.frame(
            size: size, anchor: CGRect(x: 2836, y: 4, width: 44, height: 40), barTop: 48, screenFrame: second)
        #expect(right.maxX == 2872)
    }
}

struct SubmenuPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let size = CGSize(width: 200, height: 100)

    @Test func opensToTheRightAlignedToRowTop() {
        let parent = CGRect(x: 100, y: 60, width: 220, height: 300)
        let frame = FlyoutPlacement.submenuFrame(size: size, parent: parent, rowTop: 250, barTop: 52, screenFrame: screen)
        #expect(frame.minX == parent.maxX)
        #expect(frame.maxY == 250)
    }

    @Test func opensToTheLeftWhenRightOverflows() {
        let parent = CGRect(x: 760, y: 60, width: 220, height: 300)
        let frame = FlyoutPlacement.submenuFrame(size: size, parent: parent, rowTop: 250, barTop: 52, screenFrame: screen)
        #expect(frame.maxX == parent.minX)
    }

    @Test func staysAboveTheBar() {
        let parent = CGRect(x: 100, y: 60, width: 220, height: 300)
        let frame = FlyoutPlacement.submenuFrame(size: size, parent: parent, rowTop: 70, barTop: 52, screenFrame: screen)
        #expect(frame.minY == 52 + FlyoutPlacement.defaultMargin)
    }
}
