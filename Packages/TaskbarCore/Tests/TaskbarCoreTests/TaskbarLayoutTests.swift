import CoreGraphics
import Foundation
import Testing
@testable import TaskbarCore

private func input(
    barWidth: CGFloat = 1200,
    labels: [CGFloat?],
    settings: TaskbarSettings = TaskbarSettings(),
    previous: SizeClass = .regular
) -> LayoutInput {
    LayoutInput(barWidth: barWidth, labelWidths: labels, settings: settings, previousSizeClass: previous)
}

@Test func leadingStartsAtMargin() {
    let result = TaskbarLayout.layout(input(labels: [60, 60, 60]))
    // 너비 = 10*2 + 24 + 8 + 60 = 112, 간격 2
    #expect(result.sizeClass == .regular)
    #expect(result.labelMode == .full)
    #expect(result.barHeight == 48)
    #expect(result.buttonFrames.count == 3)
    #expect(result.buttonFrames[0] == CGRect(x: 12, y: 4, width: 112, height: 40))
    #expect(result.buttonFrames[1].minX == 126)  // 12 + 112 + 2
    #expect(result.buttonFrames[2].minX == 240)  // 126 + 112 + 2
}

@Test func trashAtTrailingEdge() {
    let result = TaskbarLayout.layout(input(labels: [60]))
    #expect(result.trashFrame.maxX == 1188)  // 1200 - 12
    #expect(result.trashFrame.width == 44)
    #expect(result.trashFrame.height == 40)
    #expect(result.trashFrame.minY == 4)  // (48 - 40) / 2
    #expect(result.dividerX == 1139)  // 1144 - 4 - 1
}

@Test func labelHiddenSetting() {
    let result = TaskbarLayout.layout(
        input(labels: [60, nil, 60], settings: TaskbarSettings(showLabels: false)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.map(\.width) == [44, 44, 44])
}

@Test func labellessButtonUsesMinWidth() {
    let result = TaskbarLayout.layout(input(labels: [nil, 60]))
    #expect(result.labelMode == .full)
    #expect(result.buttonFrames.map(\.width) == [44, 112])
}

@Test func labelWidthCappedAtMax() {
    let result = TaskbarLayout.layout(input(labels: [500]))
    #expect(result.buttonFrames[0].width == 200)
}

@Test func alwaysCompact() {
    let result = TaskbarLayout.layout(
        input(labels: [nil, 60], settings: TaskbarSettings(smallButtons: .always)))
    #expect(result.sizeClass == .compact)
    #expect(result.barHeight == 32)
    #expect(result.buttonFrames[0] == CGRect(x: 12, y: 2, width: 32, height: 28))
    // 너비 = 8*2 + 16 + 8 + 60 = 100
    #expect(result.buttonFrames[1].width == 100)
    #expect(result.trashFrame.width == 32)
    #expect(result.trashFrame.maxX == 1188)
}

@Test func whenFullSwitchesToCompact() {
    // 12 * 112 + 11 * 2 = 1366 > 앱 영역 1135 - 12 = 1123 → compact
    // compact: 12 * 100 + 22 = 1222 > 앱 영역 1200 - 12 - 32 - 4 - 1 - 4 - 12 = 1135 이므로 말줄임까지 이어짐
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 12), settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .compact)
    #expect(result.barHeight == 32)
}

@Test func whenFullStaysRegularWhenFits() {
    let result = TaskbarLayout.layout(
        input(labels: [60, 60], settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .regular)
}

@Test func whenFullHysteresis() {
    // 정상 크기 앱 영역 = 12 ~ 1135(dividerX 1139 - 4), 폭 1123
    // 레이블 없는 버튼 20개 = 20 * 44 + 간격 20 * 2 = 920, 레이블 버튼 너비 = 52 + 레이블 폭
    let settings = TaskbarSettings(smallButtons: .whenFull)
    // 레이블 폭 131 → 전체 920 + 183 = 1103, 여유 20 < 44 → compact 유지
    let tight = TaskbarLayout.layout(
        input(labels: Array(repeating: nil, count: 20) + [131], settings: settings, previous: .compact))
    #expect(tight.sizeClass == .compact)
    // 레이블 폭 101 → 전체 920 + 153 = 1073, 여유 50 >= 44 → regular 복귀
    let roomy = TaskbarLayout.layout(
        input(labels: Array(repeating: nil, count: 20) + [101], settings: settings, previous: .compact))
    #expect(roomy.sizeClass == .regular)
}

@Test func truncatesBeforeHiding() {
    // 레이블 버튼 12개: 전체 너비 12 * 112 + 22 = 1366 > 1123
    let result = TaskbarLayout.layout(input(labels: Array(repeating: 60, count: 12)))
    #expect(result.sizeClass == .regular)
    #expect(result.labelMode == .truncated)
    #expect(result.buttonFrames.allSatisfy { $0.width >= 44 })
    #expect(result.buttonFrames.allSatisfy { $0.width < 112 })
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)  // 앱 영역을 정확히 채움
    #expect(abs(result.buttonFrames[0].width - (1123 - 22) / 12) < 0.001)  // 같은 비율이므로 동일 너비
}

@Test func truncationFloorsAtMinWidth() {
    // 레이블 버튼 폭 112와 200, 나머지 레이블 없는 버튼 10개(44).
    // 고정 = 440 + 간격 2 * 11 = 462. 남는 1123 - 462 = 661 를 레이블 버튼 두 개에 비율 배분.
    // 전체 폭 112 + 200 = 312 → 비율 661/312 > 1 이라 넘치지 않음. 폭을 키워 확인하려면 개수를 늘림.
    let labels: [CGFloat?] = Array(repeating: nil, count: 22) + [60, 500]
    // 고정 = 22 * 44 = 968, 간격 2 * 23 = 46, 남는 폭 = 1123 - 968 - 46 = 109
    // 레이블 버튼 전체 폭 112 + 200 = 312, 비율 109/312 = 0.349 → 112 * 0.349 = 39.1 < 44 로 바닥 44,
    // 나머지 = 109 - 44 = 65 (200 버튼) 이 되어 44 이상이므로 확정
    let result = TaskbarLayout.layout(input(labels: labels))
    #expect(result.labelMode == .truncated)
    #expect(abs(result.buttonFrames[22].width - 44) < 0.001)
    #expect(abs(result.buttonFrames[23].width - 65) < 0.001)
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)
}

@Test func hidesWhenStillOverflowing() {
    // 24개의 최소 폭 합 = 24 * 44 + 23 * 2 = 1102 <= 1123 이라 말줄임, 26개 = 1144 + 50 = 1194 > 1123 → 숨김
    let result = TaskbarLayout.layout(input(labels: Array(repeating: 60, count: 26)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.allSatisfy { $0.width == 44 })
}

@Test func hidesInCompactToo() {
    // compact 앱 영역 = 1200 - 12 - 32 - 4 - 1 - 4 - 12 = 1135, 최소 폭 32: 40개 = 1280 + 78 = 1358 > 1135
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .compact)
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.allSatisfy { $0.width == 32 })
}

@Test func centerAlignment() {
    let result = TaskbarLayout.layout(
        input(labels: [60, 60, 60], settings: TaskbarSettings(alignment: .center)))
    // 묶음 폭 = 3 * 112 + 4 = 340, 시작 = 600 - 170 = 430
    #expect(result.buttonFrames[0].minX == 430)
    let bundle = result.buttonFrames.last!.maxX + result.buttonFrames.first!.minX
    #expect(bundle / 2 == 600)
}

@Test func centerShiftsLeftWhenCrowded() {
    // 묶음 폭 = 9 * 112 + 16 = 1024, 가운데 시작 = 600 - 512 = 88, 오른쪽 끝 = 1112 < 1139 이므로 이동 없음
    // 좁은 바(너비 800): 묶음 폭 = 6 * 112 + 10 = 682, 가운데 시작 = 400 - 341 = 59, 끝 = 741
    // 구분선 dividerX = 800 - 12 - 44 - 4 - 1 = 739, 한계 = 735, 초과 6 → 시작 53
    let result = TaskbarLayout.layout(
        input(barWidth: 800, labels: Array(repeating: 60, count: 6), settings: TaskbarSettings(alignment: .center)))
    #expect(result.dividerX == 739)
    #expect(result.buttonFrames.last!.maxX == 735)
    #expect(result.buttonFrames[0].minX == 53)
}

@Test func centerNeverLeftOfMargin() {
    // 넘침으로 말줄임이 걸려 묶음이 앱 영역 전체를 채우면 시작은 12
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 12), settings: TaskbarSettings(alignment: .center)))
    #expect(abs(result.buttonFrames[0].minX - 12) < 0.001)
}

@Test func emptyList() {
    let result = TaskbarLayout.layout(input(labels: []))
    #expect(result.buttonFrames.isEmpty)
    #expect(result.labelMode == .full)
}
