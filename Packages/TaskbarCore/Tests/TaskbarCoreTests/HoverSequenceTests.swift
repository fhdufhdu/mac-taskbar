import Testing
@testable import TaskbarCore

@Test func enterSchedulesOpen() {
    var sequence = HoverSequence()
    let result1 = sequence.enter("a", open: nil)
    #expect(result1 == .schedule(closingOpen: false))
    #expect(sequence.pending == "a")
    let result2 = sequence.fire("a")
    #expect(result2)
    #expect(sequence.pending == nil)
}

@Test func enterOpenOwnerKeepsOpen() {
    var sequence = HoverSequence()
    let result3 = sequence.enter("a", open: "a")
    #expect(result3 == .keepOpen)
    #expect(sequence.pending == nil)
}

@Test func enterBBeforeExitAClosesAFirst() {
    // 지연 0에서 A 버튼을 떠나기 전에 B 버튼에 들어온 경우
    var sequence = HoverSequence()
    _ = sequence.enter("a", open: nil)
    let result4 = sequence.fire("a")
    #expect(result4)
    let result5 = sequence.enter("b", open: "a")
    #expect(result5 == .schedule(closingOpen: true))
    // A가 이미 닫힌 뒤 도착한 A의 exit는 B의 예약을 건드리지 않는다.
    let result6 = sequence.exit("a", open: nil)
    #expect(result6 == HoverSequence.Exit(cancelsPending: false, schedulesClose: false))
    #expect(sequence.pending == "b")
    let result7 = sequence.fire("b")
    #expect(result7)
}

@Test func staleFireIsIgnored() {
    var sequence = HoverSequence()
    _ = sequence.enter("a", open: nil)
    _ = sequence.enter("b", open: nil)
    let result8 = sequence.fire("a")
    #expect(!result8)
    let result9 = sequence.fire("b")
    #expect(result9)
    let result10 = sequence.fire("b")
    #expect(!result10)
}

@Test func exitCancelsPendingOrSchedulesClose() {
    var sequence = HoverSequence()
    _ = sequence.enter("a", open: nil)
    let result11 = sequence.exit("a", open: nil)
    #expect(result11 == HoverSequence.Exit(cancelsPending: true, schedulesClose: false))
    let result12 = sequence.fire("a")
    #expect(!result12)
    let result13 = sequence.exit("a", open: "a")
    #expect(result13 == HoverSequence.Exit(cancelsPending: false, schedulesClose: true))
}
