import Testing
@testable import TaskbarCore

struct BadgeTextTests {
    @Test func nilIsNone() { #expect(BadgeText.display(nil) == .none) }
    @Test func emptyIsDot() { #expect(BadgeText.display("") == .dot) }
    @Test func bulletIsDot() { #expect(BadgeText.display("•") == .dot) }
    @Test func smallNumber() { #expect(BadgeText.display("3") == .text("3")) }
    @Test func ninetyNineKept() { #expect(BadgeText.display("99") == .text("99")) }
    @Test func hundredCapped() { #expect(BadgeText.display("100") == .text("99+")) }
    @Test func zeroKept() { #expect(BadgeText.display("0") == .text("0")) }
    @Test func largeNumber() { #expect(BadgeText.display("128") == .text("99+")) }
    @Test func nonNumericKept() { #expect(BadgeText.display("새") == .text("새")) }
}
