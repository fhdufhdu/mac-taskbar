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
}
