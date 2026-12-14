import Foundation
import Testing
@testable import TaskbarCore

@Suite struct DockAutohideTests {
    private let user = DockPrefsSnapshot(autohide: true, autohideDelay: 0.2, tileSize: 64, orientation: "left")

    @Test func hiddenValuesKeepSmallDockAtBottom() {
        #expect(DockAutohide.hiddenValues(original: user)
            == DockPrefsSnapshot(autohide: false, autohideDelay: 0.2, tileSize: 16, orientation: "bottom"))
    }

    @Test func decodesSnapshotWithoutTileSize() throws {
        let data = Data(#"{"autohide":false,"autohideDelay":0.5}"#.utf8)
        let snapshot = try JSONDecoder().decode(DockPrefsSnapshot.self, from: data)
        #expect(snapshot == DockPrefsSnapshot(autohide: false, autohideDelay: 0.5, tileSize: nil))
    }

    @Test func isAppliedDetects() {
        #expect(DockAutohide.isApplied(DockAutohide.hiddenValues(original: user)))
        #expect(!DockAutohide.isApplied(user))
        #expect(!DockAutohide.isApplied(DockPrefsSnapshot(autohide: false, autohideDelay: nil, tileSize: 48, orientation: "bottom")))
        #expect(!DockAutohide.isApplied(DockPrefsSnapshot(autohide: true, autohideDelay: 1000, tileSize: 16, orientation: "bottom")))
    }

    @Test func originalNotOverwritten() {
        let applied = DockAutohide.hiddenValues(original: user)
        #expect(DockAutohide.shouldSaveOriginal(current: user, saved: nil))
        #expect(!DockAutohide.shouldSaveOriginal(current: user, saved: user))
        #expect(!DockAutohide.shouldSaveOriginal(current: applied, saved: nil))
    }

    @Test func clearsHiddenValuesWhenNothingSaved() {
        let applied = DockAutohide.hiddenValues(original: user)
        #expect(DockAutohide.shouldClearHiddenValues(current: applied, saved: nil))
        #expect(!DockAutohide.shouldClearHiddenValues(current: applied, saved: user))
        #expect(!DockAutohide.shouldClearHiddenValues(current: user, saved: nil))
    }
}
