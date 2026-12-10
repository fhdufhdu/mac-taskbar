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
    #expect(settings.previewCloseDelayMs == 300)
    #expect(settings.appearance == .system)
}

@Test func roundTrip() throws {
    let settings = TaskbarSettings(
        hideDock: true, showOnlyOwnScreenWindows: true, alignment: .center,
        showLabels: false, smallButtons: .always, previewDelayMs: 1200,
        previewCloseDelayMs: 750, appearance: .dark)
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

@Test func previewCloseDelayClampsToRange() throws {
    #expect(TaskbarSettings(previewCloseDelayMs: -5).previewCloseDelayMs == 0)
    #expect(TaskbarSettings(previewCloseDelayMs: 9000).previewCloseDelayMs == 2000)
    #expect(TaskbarSettings(previewCloseDelayMs: 0).previewCloseDelayMs == 0)
    #expect(TaskbarSettings(previewCloseDelayMs: 2000).previewCloseDelayMs == 2000)
    var settings = TaskbarSettings()
    settings.previewCloseDelayMs = 7000
    #expect(settings.previewCloseDelayMs == 2000)
    let high = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"previewCloseDelayMs":5000}"#.utf8))
    #expect(high.previewCloseDelayMs == 2000)
    let low = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"previewCloseDelayMs":-1}"#.utf8))
    #expect(low.previewCloseDelayMs == 0)
}

@Test func previewCloseDelayMissingKeyDefaults() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"previewDelayMs":100}"#.utf8))
    #expect(decoded.previewCloseDelayMs == 300)
    #expect(decoded.previewDelayMs == 100)
}

@Test func appearanceMissingKeyIsSystem() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.appearance == .system)
}

@Test func appearanceDecodesStoredValues() throws {
    let light = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"appearance":"light"}"#.utf8))
    #expect(light.appearance == .light)
    let dark = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"appearance":"dark"}"#.utf8))
    #expect(dark.appearance == .dark)
    let unknown = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"appearance":"sepia"}"#.utf8))
    #expect(unknown.appearance == .system)
}

@Test func hoverKeysEnabledMissingKeyIsTrue() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.hoverKeysEnabled)
    #expect(TaskbarSettings().hoverKeysEnabled)
}

@Test func hoverKeysEnabledDecodesStoredValue() throws {
    let off = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"hoverKeysEnabled":false}"#.utf8))
    #expect(!off.hoverKeysEnabled)
}

@Test func rectangleGapMissingKeyIsFalse() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(!decoded.rectangleGap)
    let on = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"rectangleGap":true}"#.utf8))
    #expect(on.rectangleGap)
}

@Test func backgroundMaterialDefaultsToAcrylic() throws {
    let missing = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(missing.backgroundMaterial == .acrylic)
    let unknown = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"backgroundMaterial":"paper"}"#.utf8))
    #expect(unknown.backgroundMaterial == .acrylic)
    let glass = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"backgroundMaterial":"liquidGlass"}"#.utf8))
    #expect(glass.backgroundMaterial == .liquidGlass)
}
