import Testing
@testable import TaskbarCore

@Suite struct DockAutohideTests {
    @Test func hiddenValues() {
        let hidden = DockAutohide.hiddenValues()
        #expect(hidden.autohide == true)
        #expect(hidden.autohideDelay == 1000)
    }

    @Test func restoreMissingKeys() {
        let original = DockPrefsSnapshot(autohide: nil, autohideDelay: nil)
        #expect(DockAutohide.restoreValues(original: original) == original)
    }

    @Test func restoreUserAutohide() {
        let original = DockPrefsSnapshot(autohide: true, autohideDelay: 0.2)
        #expect(DockAutohide.restoreValues(original: original) == original)
    }

    @Test func isAppliedDetects() {
        #expect(DockAutohide.isApplied(DockPrefsSnapshot(autohide: true, autohideDelay: 1000)))
        #expect(!DockAutohide.isApplied(DockPrefsSnapshot(autohide: true, autohideDelay: 0.2)))
    }

    @Test func originalNotOverwritten() {
        let user = DockPrefsSnapshot(autohide: false, autohideDelay: 0)
        let applied = DockAutohide.hiddenValues()
        #expect(DockAutohide.shouldSaveOriginal(current: user, saved: nil))
        #expect(!DockAutohide.shouldSaveOriginal(current: user, saved: user))
        #expect(!DockAutohide.shouldSaveOriginal(current: applied, saved: nil))
    }

    @Test func clearsHiddenValuesWhenNothingSaved() {
        let user = DockPrefsSnapshot(autohide: false, autohideDelay: 0)
        #expect(DockAutohide.shouldClearHiddenValues(current: DockAutohide.hiddenValues(), saved: nil))
        #expect(!DockAutohide.shouldClearHiddenValues(current: DockAutohide.hiddenValues(), saved: user))
        #expect(!DockAutohide.shouldClearHiddenValues(current: user, saved: nil))
    }
}
