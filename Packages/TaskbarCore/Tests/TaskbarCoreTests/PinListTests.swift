import Foundation
import Testing
@testable import TaskbarCore

struct PinListTests {
    @Test func pinAppendsWhenNoIndex() {
        var list = PinList()
        list.pin("a")
        list.pin("b")
        #expect(list.bundleIDs == ["a", "b"])
    }

    @Test func pinAtIndexInserts() {
        var list = PinList(bundleIDs: ["a", "b"])
        list.pin("c", at: 0)
        #expect(list.bundleIDs == ["c", "a", "b"])
        list.pin("d", at: 99)
        #expect(list.bundleIDs == ["c", "a", "b", "d"])
    }

    @Test func pinIgnoresDuplicate() {
        var list = PinList(bundleIDs: ["a"])
        list.pin("a")
        #expect(list.bundleIDs == ["a"])
    }

    @Test func unpinRemoves() {
        var list = PinList(bundleIDs: ["a", "b"])
        list.unpin("a")
        #expect(list.bundleIDs == ["b"])
        #expect(!list.contains("a"))
        #expect(list.contains("b"))
    }

    @Test func moveReorders() {
        var list = PinList(bundleIDs: ["a", "b", "c"])
        list.move("c", to: 0)
        #expect(list.bundleIDs == ["c", "a", "b"])
        list.move("c", to: 99)
        #expect(list.bundleIDs == ["a", "b", "c"])
        list.move("zzz", to: 0)
        #expect(list.bundleIDs == ["a", "b", "c"])
    }

    @Test func importsDockOrder() {
        let plist: [String: Any] = [
            "persistent-apps": [
                ["tile-data": ["bundle-identifier": "com.a"]],
                ["tile-data": ["file-label": "x"]],
                ["tile-data": ["bundle-identifier": "com.b"]],
                ["tile-data": ["bundle-identifier": "com.a"]],
            ] as [[String: Any]],
        ]
        #expect(PinList.importing(dockPlist: plist).bundleIDs == ["com.a", "com.b"])
    }

    @Test func moveNegativeIndexGoesToEnd() {
        var list = PinList(bundleIDs: ["a", "b", "c"])
        list.move("a", to: -1)
        #expect(list.bundleIDs == ["b", "c", "a"])
    }

    @Test func decodingDropsDuplicates() throws {
        let data = Data(#"{"bundleIDs":["a","b","a"]}"#.utf8)
        let list = try JSONDecoder().decode(PinList.self, from: data)
        #expect(list.bundleIDs == ["a", "b"])
        let round = try JSONDecoder().decode(PinList.self, from: JSONEncoder().encode(list))
        #expect(round == list)
    }

    @Test func initDropsDuplicates() {
        #expect(PinList(bundleIDs: ["a", "b", "a"]).bundleIDs == ["a", "b"])
    }

    // 버튼 4개(폭 44, 간격 2, x 12부터), 고정 3개.
    private let dropFrames = (0..<4).map { CGRect(x: 12 + CGFloat($0) * 46, y: 4, width: 44, height: 40) }

    @Test func dropBeforeFirst() {
        #expect(PinList.dropIndex(dragX: 14, buttonFrames: dropFrames, pinnedCount: 3) == 0)
    }

    @Test func dropBetween() {
        #expect(PinList.dropIndex(dragX: 60, buttonFrames: dropFrames, pinnedCount: 3) == 1)
    }

    @Test func dropAfterLastPinned() {
        #expect(PinList.dropIndex(dragX: 150, buttonFrames: dropFrames, pinnedCount: 3) == 3)
    }

    @Test func dropOutside() {
        #expect(PinList.dropIndex(dragX: 400, buttonFrames: dropFrames, pinnedCount: 3) == nil)
        #expect(PinList.dropIndex(dragX: 4, buttonFrames: dropFrames, pinnedCount: 3) == nil)
    }

    @Test func dropAreaEndsAtPinDivider() {
        // 고정 2개(12, 58), 구분선 x 106, 비고정 2개(111, 157)
        let frames = [12, 58, 111, 157].map { CGRect(x: CGFloat($0), y: 4, width: 44, height: 40) }
        #expect(PinList.dropIndex(dragX: 104, buttonFrames: frames, pinnedCount: 2, pinDividerX: 106) == 2)
        #expect(PinList.dropIndex(dragX: 107, buttonFrames: frames, pinnedCount: 2, pinDividerX: 106) == 2)
        // 구분선 오른쪽 여백(첫 비고정 버튼 왼쪽 끝 111)까지도 고정 목록 끝입니다.
        #expect(PinList.dropIndex(dragX: 111, buttonFrames: frames, pinnedCount: 2, pinDividerX: 106) == 2)
        #expect(PinList.dropIndex(dragX: 112, buttonFrames: frames, pinnedCount: 2, pinDividerX: 106) == nil)
        #expect(PinList.dropIndex(dragX: 140, buttonFrames: frames, pinnedCount: 2, pinDividerX: 106) == nil)
    }

    @Test func dropAreaStopsAtTrashDivider() {
        // 고정만 3개, 휴지통 구분선 x 152: 마지막 버튼 + 버튼 하나(192)가 아니라 구분선까지
        #expect(PinList.dropIndex(dragX: 150, buttonFrames: dropFrames, pinnedCount: 3, trashDividerX: 152) == 3)
        #expect(PinList.dropIndex(dragX: 160, buttonFrames: dropFrames, pinnedCount: 3, trashDividerX: 152) == nil)
    }

    @Test func dropAreaWithNoPinsIsFirstButtonOnly() {
        let frames = [12, 58].map { CGRect(x: CGFloat($0), y: 4, width: 44, height: 40) }
        #expect(PinList.dropIndex(dragX: 40, buttonFrames: frames, pinnedCount: 0) == 0)
        #expect(PinList.dropIndex(dragX: 80, buttonFrames: frames, pinnedCount: 0) == nil)
    }

    @Test func placeMovesPinnedForwardAndBackward() {
        var list = PinList(bundleIDs: ["a", "b", "c"])
        list.place("a", atInsertionIndex: 3)
        #expect(list.bundleIDs == ["b", "c", "a"])
        list.place("a", atInsertionIndex: 1)
        #expect(list.bundleIDs == ["b", "a", "c"])
        list.place("a", atInsertionIndex: 2)
        #expect(list.bundleIDs == ["b", "a", "c"])
    }

    @Test func placePinsUnpinnedApp() {
        var list = PinList(bundleIDs: ["a", "b"])
        list.place("x", atInsertionIndex: 1)
        #expect(list.bundleIDs == ["a", "x", "b"])
        list.place("y", atInsertionIndex: 3)
        #expect(list.bundleIDs == ["a", "x", "b", "y"])
    }

    @Test func movePinnedByOffsetClamps() {
        var list = PinList(bundleIDs: ["a", "b", "c"])
        list.movePinned("b", by: 1)
        #expect(list.bundleIDs == ["a", "c", "b"])
        list.movePinned("b", by: 1)
        #expect(list.bundleIDs == ["a", "c", "b"])
        list.movePinned("b", by: -5)
        #expect(list.bundleIDs == ["b", "a", "c"])
        list.movePinned("zz", by: 1)
        #expect(list.bundleIDs == ["b", "a", "c"])
    }
}
