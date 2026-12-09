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
    #expect(result.labelMode == .truncated)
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

    // 같은 빡빡한 입력(여유 20)이어도 직전이 regular면 regular 유지
    let stayRegular = TaskbarLayout.layout(
        input(labels: Array(repeating: nil, count: 20) + [131], settings: settings, previous: .regular))
    #expect(stayRegular.sizeClass == .regular)

    // 레이블 폭 107 → 전체 920 + 159 = 1079, 여유 1123 - 1079 = 44 → 경계 포함으로 regular 복귀
    let boundary = TaskbarLayout.layout(
        input(labels: Array(repeating: nil, count: 20) + [107], settings: settings, previous: .compact))
    #expect(boundary.sizeClass == .regular)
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
    // 레이블 없는 버튼 22개(44)와 레이블 버튼 2개(전체 폭 112, 200).
    // 고정 = 22 * 44 + 간격 23 * 2 = 1014, 레이블 버튼에 남는 폭 = 1123 - 1014 = 109
    // 비율 109/312 = 0.349 → 112 * 0.349 = 39.1 < 44 라 첫 버튼은 44에 고정, 나머지 200 버튼 = 109 - 44 = 65
    let labels: [CGFloat?] = Array(repeating: nil, count: 22) + [60, 500]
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

@Test func centerClampsAtMarginWhenHidden() {
    // 최소 폭 40개 = 40 * 44 + 78 = 1838 > 1123 → 숨김, 가운데 시작이 12보다 왼쪽이면 12로 고정
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(alignment: .center)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames[0].minX == 12)
}
