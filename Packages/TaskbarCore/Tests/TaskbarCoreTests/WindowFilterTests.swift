import CoreGraphics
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

    @Test func smallUntitledDialogIsHidden() {
        #expect(!WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", size: CGSize(width: 84, height: 77)))
        #expect(!WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", size: CGSize(width: 53, height: 48)))
    }

    @Test func largeTitledOrUnsizedDialogsAndSmallFloatingWindowsAreListed() {
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", size: CGSize(width: 260, height: 120)))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "확인", size: CGSize(width: 84, height: 77)))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXDialog", title: "", size: nil))
        #expect(WindowFilter.isListed(bundleID: "com.example.app", subrole: "AXFloatingWindow", title: "", size: CGSize(width: 53, height: 48)))
    }
}
