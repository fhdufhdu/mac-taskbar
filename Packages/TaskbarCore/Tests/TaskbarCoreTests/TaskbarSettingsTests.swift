import Foundation
import Testing
@testable import TaskbarCore

@Test func defaults() {
    let settings = TaskbarSettings()
    #expect(settings.hideDock == false)
    #expect(settings.showOnlyOwnScreenWindows == false)
    #expect(settings.alignment == .leading)
    #expect(settings.showLabels == true)
    #expect(settings.smallButtons == .never)
    #expect(settings.hideScreenRecordingHint == false)
}

@Test func roundTrip() throws {
    let settings = TaskbarSettings(
        hideDock: true, showOnlyOwnScreenWindows: true, alignment: .center,
        showLabels: false, smallButtons: .always, hideScreenRecordingHint: true)
    let data = try JSONEncoder().encode(settings)
    #expect(try JSONDecoder().decode(TaskbarSettings.self, from: data) == settings)
}

@Test func decodesMissingKeys() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data("{}".utf8))
    #expect(decoded == TaskbarSettings())
}
