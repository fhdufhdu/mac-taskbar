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

    public init(barWidth: CGFloat, labelWidths: [CGFloat?], settings: TaskbarSettings, previousSizeClass: SizeClass) {
        self.barWidth = barWidth
        self.labelWidths = labelWidths
        self.settings = settings
        self.previousSizeClass = previousSizeClass
    }
}

/// 배치 계산 결과다. x는 막대 왼쪽 끝, y는 막대 위쪽 끝에서 잰 값이다.
public struct LayoutResult: Sendable, Equatable {
    public var sizeClass: SizeClass
    /// `.truncated`에서 최소 폭까지 줄어든 레이블 버튼은 레이블이 들어갈 자리가 없으므로 소비자가 레이블을 숨긴다.
    public var labelMode: LabelMode
    /// 입력 `labelWidths`와 같은 순서의 버튼 프레임이다.
    public var buttonFrames: [CGRect]
    public var trashFrame: CGRect
    public var dividerX: CGFloat
    public var barHeight: CGFloat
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

    private static let dividerWidth: CGFloat = 1

    /// 버튼 사이 간격입니다.
    public static let buttonGap = DesignTokens.space2

    private struct Geometry {
        let trashMinX: CGFloat
        let dividerX: CGFloat
        let appEnd: CGFloat
        let available: CGFloat
    }

    private static func geometry(barWidth: CGFloat, metrics: Metrics) -> Geometry {
        let trashMinX = barWidth - DesignTokens.space12 - metrics.minWidth
        let dividerX = trashMinX - DesignTokens.space4 - dividerWidth
        let appEnd = dividerX - DesignTokens.space4
        return Geometry(
            trashMinX: trashMinX, dividerX: dividerX, appEnd: appEnd, available: appEnd - DesignTokens.space12)
    }

    public static func layout(_ input: LayoutInput) -> LayoutResult {
        let settings = input.settings
        let regular = Metrics.regular
        let showLabels = settings.showLabels

        let sizeClass: SizeClass
        switch settings.smallButtons {
        case .never:
            sizeClass = .regular
        case .always:
            sizeClass = .compact
        case .whenFull:
            let fullWidth = totalWidth(fullWidths(input.labelWidths, showLabels: showLabels, metrics: regular))
            let available = geometry(barWidth: input.barWidth, metrics: regular).available
            let margin = input.previousSizeClass == .compact ? regular.minWidth : 0
            sizeClass = fullWidth + margin <= available ? .regular : .compact
        }

        let metrics = sizeClass == .regular ? Metrics.regular : Metrics.compact
        let area = geometry(barWidth: input.barWidth, metrics: metrics)
        let trashMinX = area.trashMinX
        let dividerX = area.dividerX
        let appEnd = area.appEnd
        let available = area.available

        let full = fullWidths(input.labelWidths, showLabels: showLabels, metrics: metrics)
        let gaps = gapWidth(count: full.count)
        var widths = full
        var labelMode: LabelMode = showLabels ? .full : .hidden

        if showLabels, full.reduce(0, +) + gaps > available {
            let allMin = metrics.minWidth * CGFloat(full.count) + gaps
            if allMin > available {
                widths = full.map { _ in metrics.minWidth }
                labelMode = .hidden
            } else {
                widths = truncate(full, floor: metrics.minWidth, target: available - gaps)
                labelMode = .truncated
            }
        }

        let bundleWidth = totalWidth(widths)
        var startX = DesignTokens.space12
        if settings.alignment == .center {
            startX = input.barWidth / 2 - bundleWidth / 2
            let excess = startX + bundleWidth - appEnd
            if excess > 0 { startX -= excess }
            startX = max(startX, DesignTokens.space12)
        }

        let y = (metrics.barHeight - metrics.buttonHeight) / 2
        var x = startX
        var frames: [CGRect] = []
        for width in widths {
            frames.append(CGRect(x: x, y: y, width: width, height: metrics.buttonHeight))
            x += width + buttonGap
        }

        return LayoutResult(
            sizeClass: sizeClass,
            labelMode: labelMode,
            buttonFrames: frames,
            trashFrame: CGRect(x: trashMinX, y: y, width: metrics.minWidth, height: metrics.buttonHeight),
            dividerX: dividerX,
            barHeight: metrics.barHeight)
    }

    private static func fullWidths(_ labelWidths: [CGFloat?], showLabels: Bool, metrics: Metrics) -> [CGFloat] {
        labelWidths.map { labelWidth in
            guard showLabels, let labelWidth else { return metrics.minWidth }
            let width = metrics.paddingX * 2 + metrics.iconSize + DesignTokens.space8 + labelWidth
            return min(max(width, metrics.minWidth), DesignTokens.buttonMaxWidth)
        }
    }

    private static func gapWidth(count: Int) -> CGFloat {
        count > 1 ? buttonGap * CGFloat(count - 1) : 0
    }

    private static func totalWidth(_ widths: [CGFloat]) -> CGFloat {
        widths.reduce(0, +) + gapWidth(count: widths.count)
    }

    /// 최소 폭보다 넓은 버튼(레이블 버튼)만 같은 비율로 줄여 합이 `target`이 되게 한다.
    /// 비율을 적용해 최소 폭 밑으로 내려간 버튼은 최소 폭에 고정하고 나머지로 비율을 다시 구한다.
    private static func truncate(_ full: [CGFloat], floor: CGFloat, target: CGFloat) -> [CGFloat] {
        var widths = full
        var pinned = full.map { $0 <= floor }
        while true {
            let pinnedSum = zip(widths, pinned).filter { $0.1 }.reduce(0) { $0 + $1.0 }
            let freeFull = zip(full, pinned).filter { !$0.1 }.reduce(0) { $0 + $1.0 }
            guard freeFull > 0 else { return widths }
            let scale = (target - pinnedSum) / freeFull
            var changed = false
            for index in full.indices where !pinned[index] {
                let scaled = full[index] * scale
                if scaled < floor {
                    widths[index] = floor
                    pinned[index] = true
                    changed = true
                } else {
                    widths[index] = scaled
                }
            }
            if !changed { return widths }
        }
    }
}
