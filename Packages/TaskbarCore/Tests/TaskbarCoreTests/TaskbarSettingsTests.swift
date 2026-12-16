import Foundation
import Testing
@testable import TaskbarCore

@Test func defaults() {
    let settings = TaskbarSettings()
    #expect(settings.hideDock == false)
    #expect(settings.showOnlyOwnScreenWindows == false)
    #expect(settings.alignment == .leading)
    #expect(settings.combineButtons == .never)
    #expect(settings.smallButtons == .never)
    #expect(settings.previewDelayMs == 500)
    #expect(settings.previewCloseDelayMs == 300)
    #expect(settings.appearance == .system)
}

@Test func roundTrip() throws {
    let settings = TaskbarSettings(
        hideDock: true, showOnlyOwnScreenWindows: true, alignment: .center,
        combineButtons: .always, smallButtons: .always, previewDelayMs: 1200,
        previewCloseDelayMs: 750, appearance: .dark)
    let data = try JSONEncoder().encode(settings)
    #expect(try JSONDecoder().decode(TaskbarSettings.self, from: data) == settings)
}

@Test func combineDefaultsToNever() throws {
    #expect(TaskbarSettings().combineButtons == .never)
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data("{}".utf8))
    #expect(decoded.combineButtons == .never)
}

@Test func legacyShowLabelsFalseMapsToAlways() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.combineButtons == .always)
}

@Test func legacyShowLabelsTrueMapsToNever() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":true}"#.utf8))
    #expect(decoded.combineButtons == .never)
}

@Test func newKeyWinsOverLegacy() throws {
    let decoded = try JSONDecoder().decode(
        TaskbarSettings.self, from: Data(#"{"showLabels":false,"combineButtons":"never"}"#.utf8))
    #expect(decoded.combineButtons == .never)
}

@Test func combineButtonsEncodesWithoutLegacyKey() throws {
    let data = try JSONEncoder().encode(TaskbarSettings(combineButtons: .whenFull))
    let json = String(decoding: data, as: UTF8.self)
    #expect(json.contains(#""combineButtons":"whenFull""#))
    #expect(!json.contains("showLabels"))
    #expect(try JSONDecoder().decode(TaskbarSettings.self, from: data).combineButtons == .whenFull)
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


@Test func flyoutAppearancesDefaultToTaskbar() throws {
    let missing = try JSONDecoder().decode(TaskbarSettings.self, from: Data("{}".utf8))
    #expect(missing.menuAppearance == .taskbar)
    #expect(missing.previewAppearance == .taskbar)
    let json = #"{"menuAppearance":"light","previewAppearance":"sepia"}"#
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(json.utf8))
    #expect(decoded.menuAppearance == .light)
    #expect(decoded.previewAppearance == .taskbar)
}


@Test func taskbarColorPerModeKeepsBaseAlpha() throws {
    let json = ##"{"taskbarColorLight":"#FF0000","taskbarColorDark":"blue"}"##
    let settings = try JSONDecoder().decode(TaskbarSettings.self, from: Data(json.utf8))
    #expect(settings.taskbarColorLight == "#FF0000")
    #expect(settings.taskbarColorDark == nil)
    let base = ThemedColor(light: RGBA(r: 0.5, g: 0.5, b: 0.5, a: 0.85), dark: RGBA(r: 0.1, g: 0.1, b: 0.1, a: 0.85))
    let color = settings.taskbarColor(base)
    #expect(color.light == RGBA(r: 1, g: 0, b: 0, a: 0.85))
    #expect(color.dark == base.dark)
}

@Test func hexRoundTripsAndContrast() {
    #expect(RGBA(hex: "#1A2B3C")?.hex == "#1A2B3C")
    #expect(RGBA(hex: "12345") == nil)
    let black = RGBA(r: 0, g: 0, b: 0, a: 1), white = RGBA(r: 1, g: 1, b: 1, a: 1)
    #expect(abs(RGBA.contrastRatio(black, white) - 21) < 0.001)
}



@Test func catDefaults() {
    let settings = TaskbarSettings()
    #expect(!settings.catsEnabled)
    #expect(settings.catCount == 2)
}

@Test func catDisplaysDefaultEmpty() {
    #expect(TaskbarSettings().catDisplays == [])
}

@Test func catDisplaysDedup() throws {
    #expect(TaskbarSettings(catDisplays: ["B", "A", "B", "C", "A"]).catDisplays == ["B", "A", "C"])
    var settings = TaskbarSettings()
    settings.catDisplays = ["X", "X", "Y"]
    #expect(settings.catDisplays == ["X", "Y"])
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"catDisplays":["A","A","B"]}"#.utf8))
    #expect(decoded.catDisplays == ["A", "B"])
    let roundTrip = try JSONDecoder().decode(
        TaskbarSettings.self, from: JSONEncoder().encode(TaskbarSettings(catDisplays: ["U1", "U2"])))
    #expect(roundTrip.catDisplays == ["U1", "U2"])
}

@Test func oldSettingsDecodeCatDisplays() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.catDisplays == [])
}

@Test func catCountClamped() throws {
    #expect(TaskbarSettings(catCount: 0).catCount == 1)
    #expect(TaskbarSettings(catCount: 9).catCount == 5)
    var settings = TaskbarSettings()
    settings.catCount = 9
    #expect(settings.catCount == 5)
    let low = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"catCount":0}"#.utf8))
    let high = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"catCount":9}"#.utf8))
    #expect(low.catCount == 1)
    #expect(high.catCount == 5)
}

@Test func oldSettingsDecodeCatDefaults() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(!decoded.catsEnabled)
    #expect(decoded.catCount == 2)
}

@Test func backgroundCaptureMissingKeyIsTrue() throws {
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: Data(#"{"showLabels":false}"#.utf8))
    #expect(decoded.captureWindowsInBackground)
    #expect(TaskbarSettings().captureWindowsInBackground)
}

@Test func backgroundCaptureRoundTripsOff() throws {
    let off = TaskbarSettings(captureWindowsInBackground: false)
    let decoded = try JSONDecoder().decode(TaskbarSettings.self, from: JSONEncoder().encode(off))
    #expect(!decoded.captureWindowsInBackground)
}
