import CoreGraphics
import Foundation

/// 버튼 크기 등급이다.
public enum SizeClass: Sendable {
    case regular, compact
}

/// 버튼 레이블 표시 방식이다.
public enum LabelMode: Sendable {
    case full, truncated, hidden
}

/// 배치 계산 입력이다. `labelWidths[i]`가 nil이면 i번째 버튼은 아이콘만 그린다.
public struct LayoutInput: Sendable {
    public var barWidth: CGFloat
    public var labelWidths: [CGFloat?]
    public var settings: TaskbarSettings
    public var previousSizeClass: SizeClass
    /// 앞쪽 `pinnedCount`개 버튼이 고정 앱이다. 버튼 수보다 크면 전부 고정으로 본다.
    public var pinnedCount: Int
    /// 버튼에 레이블을 그리는지 여부다. false면 모든 버튼이 아이콘 폭이다.
    public var showLabels: Bool

    public init(
        barWidth: CGFloat, labelWidths: [CGFloat?], settings: TaskbarSettings, previousSizeClass: SizeClass,
        pinnedCount: Int = 0, showLabels: Bool = true
    ) {
        self.barWidth = barWidth
        self.labelWidths = labelWidths
        self.settings = settings
        self.previousSizeClass = previousSizeClass
        self.pinnedCount = pinnedCount
        self.showLabels = showLabels
    }
}

/// 배치 계산 결과다. x는 막대 왼쪽 끝, y는 막대 위쪽 끝에서 잰 값이다.
public struct LayoutResult: Sendable, Equatable {
    public var sizeClass: SizeClass
    /// `.truncated`에서 최소 폭까지 줄어든 레이블 버튼은 레이블이 들어갈 자리가 없으므로 소비자가 레이블을 숨긴다.
    public var labelMode: LabelMode
    /// 입력 `labelWidths`와 같은 순서의 버튼 프레임이다.
    public var buttonFrames: [CGRect]
    /// 마지막 앱 버튼 바로 뒤에 놓인다.
    public var trashFrame: CGRect
    /// 휴지통 앞 구분선 x다. 앱이 하나도 없으면 nil이다.
    public var dividerX: CGFloat?
    /// 앱 버튼을 그릴 수 있는 오른쪽 끝 x다. 이보다 오른쪽으로 넘친 버튼은 잘라 내므로 휴지통은 항상 막대 안에 보인다.
    public var appAreaEnd: CGFloat
    /// 고정·비고정 구분선 x다. 고정과 비고정 버튼이 모두 있을 때만 값이 있다.
    public var pinDividerX: CGFloat?
    /// 막대 오른쪽 끝의 바탕화면 보기 버튼이다. 막대 높이 전체를 차지한다.
    public var showDesktopFrame: CGRect
    public var barHeight: CGFloat

    /// `index`번째 버튼이 앱 영역 밖으로 넘쳐 전부 잘렸으면 true입니다. 범위 밖 인덱스는 false입니다.
    public func isButtonClipped(at index: Int) -> Bool {
        buttonFrames.indices.contains(index) && buttonFrames[index].minX >= appAreaEnd
    }
}

public enum TaskbarLayout {
    private struct Metrics {
        let barHeight: CGFloat
        let buttonHeight: CGFloat
        let minWidth: CGFloat
        let paddingX: CGFloat
        let iconSize: CGFloat

        static let regular = Metrics(
            barHeight: DesignTokens.taskbarHeight, buttonHeight: DesignTokens.buttonHeight,
            minWidth: DesignTokens.buttonMinWidth, paddingX: DesignTokens.buttonPaddingX,
            iconSize: DesignTokens.iconSize)
        static let compact = Metrics(
            barHeight: DesignTokens.taskbarHeightCompact, buttonHeight: DesignTokens.buttonHeightCompact,
            minWidth: DesignTokens.buttonMinWidthCompact, paddingX: DesignTokens.buttonPaddingXCompact,
            iconSize: DesignTokens.iconSizeCompact)
    }

    /// 구분선 선 하나의 너비다.
    public static let dividerWidth: CGFloat = 1

    /// 버튼 사이 간격입니다.
    public static let buttonGap = DesignTokens.space4

    /// 구분선 한 개가 차지하는 폭이다(양옆 `space4` 포함).
    public static let dividerSpan = DesignTokens.space4 + dividerWidth + DesignTokens.space4

    /// 바탕화면 보기 버튼 폭이다.
    public static let showDesktopWidth = DesignTokens.space12

    /// 오른쪽 끝에서 휴지통까지 비워 두는 폭이다. 바탕화면 보기 버튼과 그 앞 여백이다.
    /// 여백이 버튼 폭의 절반 + 12pt 이상이라 버튼 중심의 24pt 원이 휴지통과 겹치지 않는다(WCAG 2.5.8).
    public static let trailingInset = DesignTokens.space12 + showDesktopWidth

    /// 고정 버튼 수를 버튼 수 안으로 맞춘 값이다.
    private static func pinned(_ input: LayoutInput) -> Int {
        min(max(input.pinnedCount, 0), input.labelWidths.count)
    }

    private static func hasPinDivider(count: Int, pinned: Int) -> Bool {
        pinned > 0 && pinned < count
    }

    private static func metrics(for sizeClass: SizeClass) -> Metrics {
        sizeClass == .regular ? .regular : .compact
    }

    /// 앱 버튼 묶음(버튼, 간격, 고정 구분선)이 쓸 수 있는 최대 폭이다. 휴지통과 그 앞 구분선, 왼쪽 여백, 오른쪽 `trailingInset`을 뺀다.
    private static func appAreaWidth(barWidth: CGFloat, metrics: Metrics) -> CGFloat {
        barWidth - DesignTokens.space12 - trailingInset - dividerSpan - metrics.minWidth
    }

    /// 버튼을 전체 레이블 폭으로 그릴 때 앱 버튼 묶음(버튼, 간격, 고정 구분선)이 차지하는 폭이다.
    public static func fullWidth(
        labelWidths: [CGFloat?], pinnedCount: Int, showLabels: Bool, sizeClass: SizeClass
    ) -> CGFloat {
        let widths = fullWidths(labelWidths, showLabels: showLabels, metrics: metrics(for: sizeClass))
        let pinned = min(max(pinnedCount, 0), widths.count)
        return totalWidth(widths, pinDivider: hasPinDivider(count: widths.count, pinned: pinned))
    }

    /// 레이아웃이 앱 버튼 묶음에 내주는 폭이다.
    public static func availableWidth(barWidth: CGFloat, sizeClass: SizeClass) -> CGFloat {
        appAreaWidth(barWidth: barWidth, metrics: metrics(for: sizeClass))
    }

    public static func layout(_ input: LayoutInput) -> LayoutResult {
        let settings = input.settings
        let regular = Metrics.regular
        let showLabels = input.showLabels
        let count = input.labelWidths.count
        let pinnedCount = pinned(input)
        let pinDivider = hasPinDivider(count: count, pinned: pinnedCount)

        let sizeClass: SizeClass
        switch settings.smallButtons {
        case .never:
            sizeClass = .regular
        case .always:
            sizeClass = .compact
        case .whenFull:
            let full = fullWidth(
                labelWidths: input.labelWidths, pinnedCount: input.pinnedCount, showLabels: showLabels,
                sizeClass: .regular)
            let available = availableWidth(barWidth: input.barWidth, sizeClass: .regular)
            let margin = input.previousSizeClass == .compact ? regular.minWidth : 0
            sizeClass = full + margin <= available ? .regular : .compact
        }

        let metrics = metrics(for: sizeClass)
        let available = availableWidth(barWidth: input.barWidth, sizeClass: sizeClass)

        let full = fullWidths(input.labelWidths, showLabels: showLabels, metrics: metrics)
        let spacing = spacingWidth(count: count, pinDivider: pinDivider)
        var widths = full
        var labelMode: LabelMode = showLabels ? .full : .hidden

        if showLabels, full.reduce(0, +) + spacing > available {
            let allMin = metrics.minWidth * CGFloat(full.count) + spacing
            if allMin > available {
                widths = full.map { _ in metrics.minWidth }
                labelMode = .hidden
            } else {
                widths = truncate(full, floor: metrics.minWidth, target: available - spacing)
                labelMode = .truncated
            }
        }

        // 휴지통까지 포함한 묶음 폭이다. 앱이 없으면 휴지통만 있다.
        let appsWidth = totalWidth(widths, pinDivider: pinDivider)
        let bundleWidth = count == 0 ? metrics.minWidth : appsWidth + dividerSpan + metrics.minWidth
        var startX = DesignTokens.space12
        if settings.alignment == .center {
            startX = input.barWidth / 2 - bundleWidth / 2
            let excess = startX + bundleWidth - (input.barWidth - trailingInset)
            if excess > 0 { startX -= excess }
            startX = max(startX, DesignTokens.space12)
        }

        let y = (metrics.barHeight - metrics.buttonHeight) / 2
        var x = startX
        var frames: [CGRect] = []
        var pinDividerX: CGFloat?
        for (index, width) in widths.enumerated() {
            frames.append(CGRect(x: x, y: y, width: width, height: metrics.buttonHeight))
            x += width
            if pinDivider, index == pinnedCount - 1 {
                pinDividerX = x + DesignTokens.space4
                x += dividerSpan
            } else {
                x += buttonGap
            }
        }
        // 마지막 버튼 뒤의 `buttonGap`은 간격이 아니므로 빼고 구분선 폭을 더한다.
        // 버튼이 앱 영역을 넘치면 휴지통은 `trailingInset` 안쪽 끝에 멈춘다.
        let trailingMinX = input.barWidth - trailingInset - metrics.minWidth
        let trashMinX = min(count == 0 ? startX : x - buttonGap + dividerSpan, trailingMinX)
        let trashDividerX = trashMinX - DesignTokens.space4 - dividerWidth

        return LayoutResult(
            sizeClass: sizeClass,
            labelMode: labelMode,
            buttonFrames: frames,
            trashFrame: CGRect(x: trashMinX, y: y, width: metrics.minWidth, height: metrics.buttonHeight),
            dividerX: count == 0 ? nil : trashDividerX,
            appAreaEnd: trashDividerX - DesignTokens.space4,
            pinDividerX: pinDividerX,
            showDesktopFrame: CGRect(
                x: input.barWidth - showDesktopWidth, y: 0, width: showDesktopWidth, height: metrics.barHeight),
            barHeight: metrics.barHeight)
    }

    private static func fullWidths(_ labelWidths: [CGFloat?], showLabels: Bool, metrics: Metrics) -> [CGFloat] {
        labelWidths.map { labelWidth in
            guard showLabels, let labelWidth else { return metrics.minWidth }
            let width = metrics.paddingX * 2 + metrics.iconSize + DesignTokens.space8 + labelWidth
            return min(max(width, metrics.minWidth), DesignTokens.buttonMaxWidth)
        }
    }

    /// 버튼 사이 간격의 합이다. 고정·비고정 사이 간격은 구분선 폭으로 바뀐다.
    private static func spacingWidth(count: Int, pinDivider: Bool) -> CGFloat {
        let gaps = count > 1 ? buttonGap * CGFloat(count - 1) : 0
        return pinDivider ? gaps + dividerSpan - buttonGap : gaps
    }

    private static func totalWidth(_ widths: [CGFloat], pinDivider: Bool) -> CGFloat {
        widths.reduce(0, +) + spacingWidth(count: widths.count, pinDivider: pinDivider)
    }

    /// 버튼 폭의 합이 `target`이 되게 줄인다. 넓은 버튼부터 깎아 줄어든 버튼끼리 같은 폭이 되게 하며,
    /// 그 폭은 `floor` 밑으로 내려가지 않는다.
    private static func truncate(_ full: [CGFloat], floor: CGFloat, target: CGFloat) -> [CGFloat] {
        let cap = max(equalCap(full, target: target), floor)
        return full.map { min($0, cap) }
    }

    /// `min(폭, cap)`의 합이 `target`이 되는 `cap`이다. 모든 폭을 그대로 둬도 `target` 이하면 가장 큰 폭이다.
    private static func equalCap(_ widths: [CGFloat], target: CGFloat) -> CGFloat {
        let sorted = widths.sorted()
        var remaining = target
        for (index, width) in sorted.enumerated() {
            let left = CGFloat(sorted.count - index)
            if width * left > remaining { return remaining / left }
            remaining -= width
        }
        return sorted.last ?? 0
    }
}
