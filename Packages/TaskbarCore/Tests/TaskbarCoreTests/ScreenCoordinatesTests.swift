import CoreGraphics
import Testing
@testable import TaskbarCore

@Test func flipsFrameBetweenAppKitAndCG() {
    let appKit = CGRect(x: 10, y: 455, width: 800, height: 600)
    let cg = ScreenCoordinates.flipped(appKit, primaryScreenHeight: 1080)
    #expect(cg == CGRect(x: 10, y: 25, width: 800, height: 600))
    #expect(ScreenCoordinates.flipped(cg, primaryScreenHeight: 1080) == appKit)
}

@Test func flipsFrameAboveAndBelowPrimaryScreen() {
    #expect(ScreenCoordinates.flipped(CGRect(x: 0, y: 1080, width: 100, height: 100), primaryScreenHeight: 1080)
        == CGRect(x: 0, y: -100, width: 100, height: 100))
    #expect(ScreenCoordinates.flipped(CGRect(x: 0, y: -1440, width: 100, height: 1440), primaryScreenHeight: 1080)
        == CGRect(x: 0, y: 1080, width: 100, height: 1440))
}
