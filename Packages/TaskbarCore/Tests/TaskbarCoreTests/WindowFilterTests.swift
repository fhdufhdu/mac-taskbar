import Testing
@testable import TaskbarCore

struct WindowFilterTests {
    @Test func standardDialogAndFloatingWindowsAreListed() {
        for subrole in ["AXStandardWindow", "AXDialog", "AXFloatingWindow"] {
            #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: subrole, title: "문서"))
        }
    }

    @Test func unreadableSubroleIsListed() {
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: nil, title: "문서"))
    }

    @Test func subroleCheckAlone() {
        #expect(WindowFilter.isListedSubrole("AXStandardWindow"))
        #expect(WindowFilter.isListedSubrole(nil))
        #expect(!WindowFilter.isListedSubrole("AXSystemDialog"))
    }

    @Test func otherSubrolesAreHidden() {
        #expect(!WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXSystemDialog", title: "x"))
        #expect(!WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXUnknown", title: "x"))
    }

    @Test func finderUntitledWindowIsHidden() {
        #expect(!WindowFilter.isListed(bundleID: "com.apple.finder", subrole: "AXStandardWindow", title: ""))
        #expect(!WindowFilter.isListed(bundleID: "com.apple.finder", subrole: nil, title: "  "))
        #expect(WindowFilter.isListed(bundleID: "com.apple.finder", subrole: "AXStandardWindow", title: "휴지통"))
    }

    @Test func untitledWindowsOfOtherAppsAreListed() {
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXStandardWindow", title: ""))
    }

    @Test func floatingLayerDialogIsHidden() {
        #expect(!WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", layer: 3))
    }

    @Test func dialogsOnOtherLayersAndFloatingWindowsAreListed() {
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", layer: 0))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", layer: 8))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", layer: nil))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXFloatingWindow", title: "", layer: 3))
    }
}
