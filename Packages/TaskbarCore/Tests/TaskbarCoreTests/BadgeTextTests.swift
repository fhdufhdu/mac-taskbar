import Testing
@testable import TaskbarCore

struct BadgeTextTests {
    @Test func nilIsNone() { #expect(BadgeText.display(nil) == .none) }
    @Test func emptyIsDot() { #expect(BadgeText.display("") == .dot) }
    @Test func bulletIsDot() { #expect(BadgeText.display("•") == .dot) }
    @Test func smallNumber() { #expect(BadgeText.display("3") == .text("3")) }
    @Test func largeNumber() { #expect(BadgeText.display("128") == .text("99+")) }
    @Test func nonNumericKept() { #expect(BadgeText.display("새") == .text("새")) }
}
