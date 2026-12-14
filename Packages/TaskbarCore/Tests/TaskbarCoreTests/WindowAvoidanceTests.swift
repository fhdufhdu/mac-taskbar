import CoreGraphics
import Testing
@testable import TaskbarCore

private func screen(thickness: Double = 48) -> ReservedScreen {
    ReservedScreen(
        id: 2, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875), thickness: thickness)
}

private let live = CGRect(x: 0, y: 0, width: 1440, height: 875)

@Test func fillsAboveTaskbar() {
    let window = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let result = WindowAvoidance.adjustedFrame(window: window, screen: screen(), tolerance: 8)
    #expect(result == CGRect(x: 0, y: 48, width: 1440, height: 827))
    #expect(result?.minY == 48)
}

@Test func compactThickness() {
    let window = CGRect(x: 0, y: 0, width: 1440, height: 875)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen(thickness: 36), tolerance: 8)?.minY == 36)
}

@Test func notSnappedUntouched() {
    let window = CGRect(x: 100, y: 200, width: 800, height: 600)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen(), tolerance: 8) == nil)
}

@Test func shrinksHalfTiledWindow() {
    let window = CGRect(x: 0, y: 0, width: 720, height: 875)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen(), tolerance: 8)
        == CGRect(x: 0, y: 48, width: 720, height: 827))
}

@Test func ignoresAlreadyAdjustedWindow() {
    let window = CGRect(x: 0, y: 48, width: 1440, height: 827)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen(), tolerance: 8) == nil)
}

@Test func ignoresWindowExtendingOffScreen() {
    let window = CGRect(x: 0, y: -100, width: 1440, height: 975)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen(), tolerance: 8) == nil)
}

@Test func reconcileGrowsBackWhenThinner() {
    let fitted = CGRect(x: 0, y: 48, width: 1440, height: 827)
    let result = WindowAvoidance.reconciledFrame(
        window: fitted, previous: screen(thickness: 48), current: screen(thickness: 36),
        liveVisibleFrame: live, tolerance: 8)
    #expect(result.frame == CGRect(x: 0, y: 36, width: 1440, height: 839))
    #expect(result.fittedToCurrent)
}

@Test func removedReservationRestoresWindow() {
    let fitted = CGRect(x: 0, y: 48, width: 1440, height: 827)
    let result = WindowAvoidance.reconciledFrame(
        window: fitted, previous: screen(), current: nil, liveVisibleFrame: live, tolerance: 8)
    #expect(result.frame == CGRect(x: 0, y: 0, width: 1440, height: 875))
    #expect(!result.fittedToCurrent)
}

@Test func windowAwayFromOldBoundaryStaysUnchanged() {
    let moved = CGRect(x: 200, y: 300, width: 800, height: 500)
    let result = WindowAvoidance.reconciledFrame(
        window: moved, previous: screen(thickness: 48), current: screen(thickness: 36),
        liveVisibleFrame: live, tolerance: 8)
    #expect(result.frame == nil)
    #expect(!result.fittedToCurrent)
}

@Test func unchangedReservationLeavesFittedWindowAlone() {
    let fitted = CGRect(x: 0, y: 48, width: 1440, height: 827)
    let result = WindowAvoidance.reconciledFrame(
        window: fitted, previous: screen(), current: screen(), liveVisibleFrame: live, tolerance: 8)
    #expect(result.frame == nil)
}

@Test func withoutPreviousBehavesLikeAdjustedFrame() {
    let window = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let result = WindowAvoidance.reconciledFrame(
        window: window, previous: nil, current: screen(), liveVisibleFrame: live, tolerance: 8)
    #expect(result.frame == CGRect(x: 0, y: 48, width: 1440, height: 827))
    #expect(result.fittedToCurrent)
}

@Test func releasedEdgeStopsAtShrunkenLiveVisibleFrame() {
    let fitted = CGRect(x: 0, y: 48, width: 1440, height: 827)
    let liveWithDock = CGRect(x: 0, y: 40, width: 1440, height: 835)
    let result = WindowAvoidance.reconciledFrame(
        window: fitted, previous: screen(), current: nil, liveVisibleFrame: liveWithDock, tolerance: 8)
    #expect(result.frame == CGRect(x: 0, y: 40, width: 1440, height: 835))
}

private func screenWithDock(thickness: Double = 48, stackedGap: Double? = nil) -> ReservedScreen {
    ReservedScreen(
        id: 2, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 36, width: 1440, height: 839), thickness: thickness, stackedGap: stackedGap)
}

@Test func dockBehindTaskbarIsNotAddedToThickness() {
    let window = CGRect(x: 0, y: 36, width: 1440, height: 839)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screenWithDock(), tolerance: 8)
        == CGRect(x: 0, y: 48, width: 1440, height: 827))
}

@Test func dockTallerThanTaskbarNeedsNoLift() {
    let window = CGRect(x: 0, y: 36, width: 1440, height: 839)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screenWithDock(thickness: 32), tolerance: 8) == nil)
}

@Test func dockArrivingBehindTaskbarLeavesFittedWindowAlone() {
    let fitted = CGRect(x: 0, y: 48, width: 1440, height: 827)
    let result = WindowAvoidance.reconciledFrame(
        window: fitted, previous: screen(), current: screenWithDock(),
        liveVisibleFrame: screenWithDock().visibleFrame, tolerance: 8)
    #expect(result.frame == nil)
    #expect(result.fittedToCurrent)
}

@Test func windowRaisedByGapOnTopOfDockComesDown() {
    let window = CGRect(x: 0, y: 84, width: 1440, height: 791)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screenWithDock(stackedGap: 48), tolerance: 8)
        == CGRect(x: 0, y: 48, width: 1440, height: 827))
}

@Test func raisedWindowStaysWithoutStackedGap() {
    let window = CGRect(x: 0, y: 84, width: 1440, height: 791)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screenWithDock(), tolerance: 8) == nil)
}

@Test func stackedGapNeedsCloseMatch() {
    let window = CGRect(x: 0, y: 88, width: 1440, height: 787)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screenWithDock(stackedGap: 48), tolerance: 8) == nil)
}

@Test func stackedGapWithoutDockAlreadyFits() {
    let screen = ReservedScreen(
        id: 2, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: live, thickness: 48, stackedGap: 48)
    let window = CGRect(x: 0, y: 48, width: 1440, height: 827)
    #expect(WindowAvoidance.adjustedFrame(window: window, screen: screen, tolerance: 8) == nil)
}
