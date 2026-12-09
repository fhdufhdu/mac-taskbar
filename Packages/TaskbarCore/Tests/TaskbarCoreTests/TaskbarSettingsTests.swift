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
    #expect(settings.previewDelayMs == 500)
}

@Test func roundTrip() throws {
    let settings = TaskbarSettings(
        hideDock: true, showOnlyOwnScreenWindows: true, alignment: .center,
        showLabels: false, smallButtons: .always, previewDelayMs: 1200)
    let data = try JSONEncoder().encode(settings)
    #expect(try JSONDecoder().decode(TaskbarSettings.self, from: data) == settings)
}

@Test func decodesMissingKeys() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data("{}".utf8))
    #expect(decoded == TaskbarSettings())
}

@Test func previewDelayClampsToRange() throws {
    #expect(TaskbarSettings(previewDelayMs: -5).previewDelayMs == 0)
    #expect(TaskbarSettings(previewDelayMs: 9000).previewDelayMs == 2000)
    #expect(TaskbarSettings(previewDelayMs: 0).previewDelayMs == 0)
    #expect(TaskbarSettings(previewDelayMs: 2000).previewDelayMs == 2000)
    let high = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"previewDelayMs":5000}"#.utf8))
    #expect(high.previewDelayMs == 2000)
    let low = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"previewDelayMs":-1}"#.utf8))
    #expect(low.previewDelayMs == 0)
}

@Test func previewDelayMissingKeyDefaults() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.previewDelayMs == 500)
}

@Test func decodesLegacyHideScreenRecordingHintKey() throws {
    let decoded = try JSONDecoder().decode(
        TaskbarSettings.self, from: Data(#"{"hideScreenRecordingHint":true,"alignment":"center"}"#.utf8))
    #expect(decoded.alignment == .center)
    #expect(decoded.previewDelayMs == 500)
}
