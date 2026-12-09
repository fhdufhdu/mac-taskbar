import Foundation
import Testing
@testable import TaskbarCore

@Test func normalizesURLValue() {
    let url = URL(fileURLWithPath: "/Applications/Mail.app/../Notes.app")
    #expect(DockURL.normalized(url)?.path == "/Applications/Notes.app")
}

@Test func normalizesFileURLString() {
    #expect(DockURL.normalized("file:///Applications/Mail.app/")?.path == "/Applications/Mail.app")
}

@Test func normalizesPlainPathString() {
    #expect(DockURL.normalized("/Applications/Mail.app")?.path == "/Applications/Mail.app")
}

@Test func trailingSlashDoesNotChangePath() {
    let withSlash = URL(fileURLWithPath: "/Applications/Mail.app/", isDirectory: true)
    let without = URL(fileURLWithPath: "/Applications/Mail.app")
    #expect(DockURL.path(of: withSlash) == DockURL.path(of: without))
}

@Test func rejectsOtherValues() {
    #expect(DockURL.normalized(nil) == nil)
    #expect(DockURL.normalized(42) == nil)
}
