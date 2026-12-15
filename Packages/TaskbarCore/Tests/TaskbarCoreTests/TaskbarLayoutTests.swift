import CoreGraphics
import Foundation
import Testing
@testable import TaskbarCore

private func input(
    barWidth: CGFloat = 1200,
    labels: [CGFloat?],
    settings: TaskbarSettings = TaskbarSettings(),
    previous: SizeClass = .regular,
    pinned: Int = 0,
    focused: Int? = nil
) -> LayoutInput {
    LayoutInput(
        barWidth: barWidth, labelWidths: labels, settings: settings, previousSizeClass: previous, pinnedCount: pinned,
        focusedIndex: focused)
}

/// 앱 영역 폭이 1123이 되는 막대 폭입니다: 1208 - 왼쪽 여백 12 - 오른쪽 `trailingInset` 24 - 휴지통 구분선 9 - 휴지통 40.
private let wideBar: CGFloat = 1208

@Test func leadingStartsAtMargin() {
    let result = TaskbarLayout.layout(input(labels: [60, 60, 60]))
    // 너비 = 10*2 + 24 + 8 + 60 = 112, 간격 4
    #expect(result.sizeClass == .regular)
    #expect(result.labelMode == .full)
    #expect(result.barHeight == 48)
    #expect(result.buttonFrames.count == 3)
    #expect(result.buttonFrames[0] == CGRect(x: 12, y: 4, width: 112, height: 40))
    #expect(result.buttonFrames[1].minX == 128)  // 12 + 112 + 4
    #expect(result.buttonFrames[2].minX == 244)  // 128 + 112 + 4
}

@Test func trashFollowsLastButton() {
    let result = TaskbarLayout.layout(input(labels: [60]))
    // 버튼 12 ~ 124, 구분선 x = 124 + 4, 휴지통 시작 = 124 + 4 + 1 + 4
    #expect(result.dividerX == 128)
    #expect(result.trashFrame == CGRect(x: 133, y: 4, width: 40, height: 40))
    #expect(result.pinDividerX == nil)
}

@Test func pinDividerBetweenPinnedAndUnpinned() {
    let result = TaskbarLayout.layout(input(labels: [nil, nil, nil, nil], pinned: 2))
    #expect(result.buttonFrames.map(\.minX) == [12, 56, 105, 149])  // 둘째 버튼 끝 96 + 4 + 1 + 4 = 105
    #expect(result.pinDividerX == 100)  // 96 + 4
    #expect(result.dividerX == 193)  // 넷째 버튼 끝 189 + 4
    #expect(result.trashFrame.minX == 198)
}

@Test func noPinDividerWhenAllPinnedOrNonePinned() {
    #expect(TaskbarLayout.layout(input(labels: [nil, nil], pinned: 2)).pinDividerX == nil)
    #expect(TaskbarLayout.layout(input(labels: [nil, nil], pinned: 0)).pinDividerX == nil)
}

@Test func pinnedCountBeyondCountIsTreatedAsAllPinned() {
    #expect(TaskbarLayout.layout(input(labels: [nil, nil], pinned: 5)).pinDividerX == nil)
}

@Test func emptyListShowsOnlyTrash() {
    let leading = TaskbarLayout.layout(input(labels: []))
    #expect(leading.trashFrame.minX == 12)
    #expect(leading.pinDividerX == nil)
    #expect(leading.dividerX == nil)
    let center = TaskbarLayout.layout(input(labels: [], settings: TaskbarSettings(alignment: .center)))
    #expect(center.trashFrame.minX == 580)  // 600 - 40 / 2
}

@Test func trashSizeFollowsSizeClass() {
    let result = TaskbarLayout.layout(
        input(labels: [60], settings: TaskbarSettings(smallButtons: .always)))
    #expect(result.trashFrame.width == 26)
    #expect(result.trashFrame.height == 28)
    #expect(result.trashFrame.minY == 4)
}

@Test func labelHiddenSetting() {
    let result = TaskbarLayout.layout(
        input(labels: [60, nil, 60], settings: TaskbarSettings(showLabels: false)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.map(\.width) == [40, 40, 40])
}

@Test func labellessButtonUsesMinWidth() {
    let result = TaskbarLayout.layout(input(labels: [nil, 60]))
    #expect(result.labelMode == .full)
    #expect(result.buttonFrames.map(\.width) == [40, 112])
}

@Test func labelWidthCappedAtMax() {
    let result = TaskbarLayout.layout(input(labels: [500]))
    #expect(result.buttonFrames[0].width == 200)
}

@Test func alwaysCompact() {
    let result = TaskbarLayout.layout(
        input(labels: [nil, 60], settings: TaskbarSettings(smallButtons: .always)))
    #expect(result.sizeClass == .compact)
    #expect(result.barHeight == 36)
    #expect(result.buttonFrames[0] == CGRect(x: 12, y: 4, width: 26, height: 28))
    // 너비 = 8*2 + 16 + 8 + 60 = 100
    #expect(result.buttonFrames[1].width == 100)
}

@Test func whenFullSwitchesToCompact() {
    // 12 * 112 + 11 * 4 = 1388 > 앱 영역 1115 → compact
    // compact: 12 * 100 + 44 = 1244 > 앱 영역 1200 - 12 - 24 - 9 - 26 = 1129 이므로 말줄임까지 이어짐
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 12), settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .compact)
    #expect(result.labelMode == .truncated)
    #expect(result.barHeight == 36)
}

@Test func whenFullStaysRegularWhenFits() {
    let result = TaskbarLayout.layout(
        input(labels: [60, 60], settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .regular)
}

@Test func whenFullHysteresis() {
    // 정상 크기 앱 영역 = 12 ~ 1135(dividerX 1139 - 4), 폭 1123
    // 레이블 없는 버튼 21개 = 21 * 40 + 간격 21 * 4 = 924, 레이블 버튼 너비 = 52 + 레이블 폭
    let settings = TaskbarSettings(smallButtons: .whenFull)
    // 레이블 폭 117 → 전체 924 + 169 = 1093, 여유 30 < 40 → compact 유지
    let tight = TaskbarLayout.layout(
        input(barWidth: wideBar, labels: Array(repeating: nil, count: 21) + [117], settings: settings, previous: .compact))
    #expect(tight.sizeClass == .compact)
    // 레이블 폭 101 → 전체 924 + 153 = 1077, 여유 46 >= 40 → regular 복귀
    let roomy = TaskbarLayout.layout(
        input(barWidth: wideBar, labels: Array(repeating: nil, count: 21) + [101], settings: settings, previous: .compact))
    #expect(roomy.sizeClass == .regular)

    // 같은 빡빡한 입력(여유 30)이어도 직전이 regular면 regular 유지
    let stayRegular = TaskbarLayout.layout(
        input(barWidth: wideBar, labels: Array(repeating: nil, count: 21) + [117], settings: settings, previous: .regular))
    #expect(stayRegular.sizeClass == .regular)

    // 레이블 폭 107 → 전체 924 + 159 = 1083, 여유 1123 - 1083 = 40 → 경계 포함으로 regular 복귀
    let boundary = TaskbarLayout.layout(
        input(barWidth: wideBar, labels: Array(repeating: nil, count: 21) + [107], settings: settings, previous: .compact))
    #expect(boundary.sizeClass == .regular)
}

@Test func truncatesBeforeHiding() {
    // 레이블 버튼 12개: 전체 너비 12 * 112 + 11 * 4 = 1388 > 1123
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: Array(repeating: 60, count: 12)))
    #expect(result.sizeClass == .regular)
    #expect(result.labelMode == .truncated)
    #expect(result.buttonFrames.allSatisfy { $0.width >= 40 })
    #expect(result.buttonFrames.allSatisfy { $0.width < 112 })
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)  // 앱 영역을 정확히 채움
    #expect(abs(result.trashFrame.maxX - 1184) < 0.001)  // 휴지통 오른쪽 끝이 막대 폭 - trailingInset
    #expect(abs(result.buttonFrames[0].width - (1123 - 44) / 12) < 0.001)  // 같은 비율이므로 동일 너비
}

@Test func truncationFloorsAtMinWidth() {
    // 레이블 없는 버튼 23개(40)와 레이블 버튼 2개(전체 폭 112, 200).
    // 고정 = 23 * 40 + 간격 24 * 4 = 1016, 레이블 버튼에 남는 폭 = 1123 - 1016 = 107
    // 두 버튼 모두 107 / 2 = 53.5로 같은 폭
    let labels: [CGFloat?] = Array(repeating: nil, count: 23) + [60, 500]
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: labels))
    #expect(result.labelMode == .truncated)
    #expect(abs(result.buttonFrames[23].width - 53.5) < 0.001)
    #expect(abs(result.buttonFrames[24].width - 53.5) < 0.001)
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)
}

@Test func truncationCutsWidestFirstToEqualWidth() {
    // 전체 폭: 레이블 10 → 62, 그 밖 200(최대). 62 + 7 * 200 + 7 * 4 = 1490 > 1123
    // 넓은 버튼 7개가 같은 폭 = (1123 - 28 - 62) / 7 = 147.57, 62 버튼은 그대로
    let labels: [CGFloat?] = [10] + Array(repeating: 300, count: 7)
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: labels))
    #expect(result.labelMode == .truncated)
    #expect(abs(result.buttonFrames[0].width - 62) < 0.001)
    let expected: CGFloat = (1123 - 28 - 62) / 7
    #expect(result.buttonFrames[1...].allSatisfy { abs($0.width - expected) < 0.001 })
}

@Test func focusedButtonKeepsFullWidth() {
    // 12개 중 3번이 맨 앞: 3번은 112 그대로, 나머지 11개 = (1123 - 44 - 112) / 11
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: Array(repeating: 60, count: 12), focused: 3))
    #expect(abs(result.buttonFrames[3].width - 112) < 0.001)
    let expected: CGFloat = (1123 - 44 - 112) / 11
    #expect(result.buttonFrames.enumerated().filter { $0.offset != 3 }.allSatisfy { abs($0.element.width - expected) < 0.001 })
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)
}

@Test func focusedButtonShrinksOnlyWhenOthersAtFloor() {
    // 24개: 나머지 23개가 40이면 23 * 40 + 23 * 4 = 1012, 맨 앞 버튼 = 1123 - 1012 = 111
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: Array(repeating: 60, count: 24), focused: 0))
    #expect(result.labelMode == .truncated)
    #expect(abs(result.buttonFrames[0].width - 111) < 0.001)
    #expect(result.buttonFrames.dropFirst().allSatisfy { abs($0.width - 40) < 0.001 })
}

@Test func focusedButtonIgnoredWhenLabelsFit() {
    let result = TaskbarLayout.layout(input(labels: [60, 60], focused: 1))
    #expect(result.labelMode == .full)
    #expect(result.buttonFrames.allSatisfy { abs($0.width - 112) < 0.001 })
}

@Test func hidesWhenStillOverflowing() {
    // 25개의 최소 폭 합 = 25 * 40 + 24 * 4 = 1096 <= 1123 이라 말줄임, 26개 = 1040 + 100 = 1140 > 1123 → 숨김
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: Array(repeating: 60, count: 26)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.allSatisfy { $0.width == 40 })
}

@Test func hidesInCompactToo() {
    // compact 앱 영역 = 1200 - 12 - 24 - 9 - 26 = 1129, 최소 폭 26: 40개 = 1040 + 156 = 1196 > 1129
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(smallButtons: .whenFull)))
    #expect(result.sizeClass == .compact)
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames.allSatisfy { $0.width == 26 })
}

@Test func centerAlignmentIncludesTrash() {
    let result = TaskbarLayout.layout(
        input(labels: [60, 60, 60], settings: TaskbarSettings(alignment: .center)))
    // 묶음 폭 = 버튼 3 * 112 + 간격 8 + 구분선 9 + 휴지통 40 = 393, 시작 = 600 - 196.5
    #expect(result.buttonFrames[0].minX == 403.5)
    #expect((result.buttonFrames[0].minX + result.trashFrame.maxX) / 2 == 600)
}

@Test func centerAlignmentWithPinDivider() {
    let result = TaskbarLayout.layout(
        input(labels: [nil, nil, nil], settings: TaskbarSettings(alignment: .center), pinned: 1))
    // 묶음 폭 = 3 * 40 + 4 + 9 + 9 + 40 = 182 (간격 하나가 구분선으로 바뀜), 시작 = 600 - 91
    #expect(result.buttonFrames[0].minX == 509)
    #expect((result.buttonFrames[0].minX + result.trashFrame.maxX) / 2 == 600)
}

@Test func pinDividerSpaceCountsTowardOverflow() {
    // 앱 영역(고정 구분선 포함) = 1123
    let result = TaskbarLayout.layout(input(barWidth: wideBar, labels: Array(repeating: 60, count: 12), pinned: 5))
    #expect(result.labelMode == .truncated)
    let total = result.buttonFrames.last!.maxX - result.buttonFrames.first!.minX
    #expect(abs(total - 1123) < 0.001)
    #expect(abs(result.trashFrame.maxX - 1184) < 0.001)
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
    // 최소 폭 40개 = 40 * 40 + 39 * 4 = 1756 > 1123 → 숨김, 가운데 시작이 12보다 왼쪽이면 12로 고정
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(alignment: .center)))
    #expect(result.labelMode == .hidden)
    #expect(result.buttonFrames[0].minX == 12)
}

@Test func overflowStartsAtMarginWhenCentered() {
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(alignment: .center), pinned: 3))
    #expect(result.buttonFrames[0].minX == 12)
    #expect(result.pinDividerX != nil)
}

@Test func pinnedOnlyTrashFollowsLastButton() {
    let result = TaskbarLayout.layout(input(labels: [nil, nil], pinned: 2))
    // 버튼 12 ~ 52, 56 ~ 96, 구분선 x = 96 + 4
    #expect(result.pinDividerX == nil)
    #expect(result.dividerX == 100)
    #expect(result.trashFrame.minX == 105)
}

@Test func unpinnedOnlyTrashFollowsLastButton() {
    let result = TaskbarLayout.layout(input(labels: [nil, nil], pinned: 0))
    #expect(result.pinDividerX == nil)
    #expect(result.dividerX == 100)
    #expect(result.trashFrame.minX == 105)
}

@Test func compactDividerPositions() {
    let result = TaskbarLayout.layout(
        input(labels: [nil, nil, nil], settings: TaskbarSettings(smallButtons: .always), pinned: 1))
    // 폭 26: 12 ~ 38, 구분선 x = 38 + 4, 47 ~ 73, 77 ~ 103, 구분선 x = 103 + 4, 휴지통 112
    #expect(result.buttonFrames.map(\.minX) == [12, 47, 77])
    #expect(result.pinDividerX == 42)
    #expect(result.dividerX == 107)
    #expect(result.trashFrame == CGRect(x: 112, y: 4, width: 26, height: 28))
}

@Test func whenFullCountsPinDividerAtBoundary() {
    // 레이블 없는 23개 + 레이블 폭 54 버튼 = 앱 영역 최대 1123보다 5 작은 1118, 고정 구분선(간격 4 대신 9)이 더해지면 정확히 1123
    let settings = TaskbarSettings(smallButtons: .whenFull)
    let atBoundary = Array(repeating: nil, count: 23) + [CGFloat(54)]
    #expect(TaskbarLayout.layout(input(barWidth: wideBar, labels: atBoundary, settings: settings, pinned: 12)).sizeClass == .regular)
    // 레이블 폭 55이면 1124가 되어 compact. 구분선이 없으면 1119이라 regular.
    let over = Array(repeating: nil, count: 23) + [CGFloat(55)]
    #expect(TaskbarLayout.layout(input(barWidth: wideBar, labels: over, settings: settings, pinned: 12)).sizeClass == .compact)
    #expect(TaskbarLayout.layout(input(barWidth: wideBar, labels: over, settings: settings, pinned: 0)).sizeClass == .regular)
}

@Test func trashStaysInsideBarWhenButtonsOverflow() {
    for alignment in [Alignment.leading, .center] {
        let result = TaskbarLayout.layout(
            input(barWidth: wideBar, labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(alignment: alignment), pinned: 5))
        #expect(result.trashFrame.maxX == 1184)  // 1208 - 24
        #expect(result.dividerX == 1139)
        #expect(result.appAreaEnd == 1135)
        // 넘친 버튼은 앱 영역에서 잘린다.
        #expect(result.buttonFrames.last!.maxX > result.appAreaEnd)
    }
}

@Test func appAreaEndIsDividerMinusMargin() {
    let result = TaskbarLayout.layout(input(labels: [nil, nil]))
    #expect(result.appAreaEnd == result.dividerX! - 4)
}

@Test func buttonsBeyondAppAreaAreClipped() {
    let result = TaskbarLayout.layout(
        input(labels: Array(repeating: 60, count: 40), settings: TaskbarSettings(alignment: .leading), pinned: 5))
    #expect(!result.isButtonClipped(at: 0))
    #expect(result.isButtonClipped(at: 39))
    #expect(!result.isButtonClipped(at: 99))
    let fits = TaskbarLayout.layout(input(labels: [nil, nil]))
    #expect(fits.buttonFrames.indices.allSatisfy { !fits.isButtonClipped(at: $0) })
}

@Test func showDesktopAtTrailingEdge() {
    let result = TaskbarLayout.layout(input(labels: [nil]))
    #expect(result.showDesktopFrame == CGRect(x: 1188, y: 0, width: 12, height: 48))
    let compact = TaskbarLayout.layout(input(labels: [nil], settings: TaskbarSettings(smallButtons: .always)))
    #expect(compact.showDesktopFrame == CGRect(x: 1188, y: 0, width: 12, height: compact.barHeight))
}
