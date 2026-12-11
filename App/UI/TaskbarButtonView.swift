import SwiftUI
import TaskbarCore

/// 앱 하나를 나타내는 버튼입니다. 채움, 테두리, 표시 막대, 배지로 앱 상태를 그립니다.
struct TaskbarButtonView: View {
    @Environment(TaskbarStore.self) private var store
    let item: TaskbarItem
    let frame: CGRect
    /// 이 버튼을 끌고 있으면 true입니다.
    let isDragging: Bool
    let labelMode: LabelMode
    let sizeClass: SizeClass
    /// 앱 영역 밖으로 넘쳐 잘렸으면 true입니다. 잘린 버튼은 보조 기술에서 숨깁니다.
    let isClipped: Bool
    /// 포인터가 버튼 위로 들어오면 true, 나가면 false로 부릅니다.
    let onHoverChange: (Bool) -> Void
    /// 보조 기술의 기본 동작입니다. 클릭과 같습니다.
    let onActivate: () -> Void
    /// 우클릭이나 Control+클릭으로 우클릭 메뉴를 엽니다.
    let onContextMenu: () -> Void
    /// 4pt 이상 움직이면 끌기로 보고, 움직일 때마다 가로 이동 거리와 막대 안 포인터 x로 부릅니다.
    let onDragChange: (CGFloat, CGFloat) -> Void
    /// 끌기를 마치고 놓았을 때 부릅니다.
    let onDragEnd: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false
    @State private var isPressed = false
    /// 주의 표시 깜빡임에서 짙은 쪽이면 true입니다.
    @State private var attentionPhaseOn = true

    private var isCompact: Bool { sizeClass == .compact }
    private var activeIndicatorWidth: CGFloat { isCompact ? DesignTokens.indicatorWidthActiveCompact : DesignTokens.indicatorWidthActive }
    private var iconSize: CGFloat { isCompact ? DesignTokens.iconSizeCompact : DesignTokens.iconSize }
    private var minWidth: CGFloat { isCompact ? DesignTokens.buttonMinWidthCompact : DesignTokens.buttonMinWidth }
    private var paddingX: CGFloat { isCompact ? DesignTokens.buttonPaddingXCompact : DesignTokens.buttonPaddingX }
    private var showsLabel: Bool { labelMode != .hidden && item.isRunning && frame.width > minWidth }
    /// 작업표시줄에서 종료를 요청한 앱이 아직 끝나지 않았으면 true입니다.
    private var isQuitting: Bool {
        let pids = store.pids(for: item)
        return !pids.isEmpty && pids.allSatisfy(QuittingApps.shared.pids.contains)
    }

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack(alignment: .bottom) {
            background
            content
            if !item.windows.isEmpty || item.needsAttention { indicator }
        }
        .task(id: item.needsAttention) { await flashAttention() }
        .frame(width: frame.width, height: frame.height)
        .shadow(
            color: .black.opacity(isDragging ? (colorScheme == .dark ? TaskbarMetrics.shadowTooltip.darkAlpha : TaskbarMetrics.shadowTooltip.lightAlpha) : 0),
            radius: TaskbarMetrics.shadowTooltip.blur / 2, y: TaskbarMetrics.shadowTooltip.offsetY)
        .contentShape(Rectangle())
        .overlay { ContextMenuTrigger(onOpen: onContextMenu) }
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(TaskbarView.barSpace))
                .onChanged { value in
                    if !isPressed { FlyoutController.shared.close() }
                    isPressed = true
                    if isDragging || hypot(value.translation.width, value.translation.height) >= TaskbarMetrics.dragStartDistance {
                        onDragChange(value.translation.width, value.location.x)
                    }
                }
                .onEnded { value in
                    isPressed = false
                    if isDragging || hypot(value.translation.width, value.translation.height) >= TaskbarMetrics.dragStartDistance {
                        onDragEnd()
                    } else {
                        store.click(item)
                    }
                })
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(isClipped)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityValue(isQuitting ? "종료 중" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onActivate() }
        .accessibilityAction(.showMenu) { onContextMenu() }
        .accessibilityActions {
            if store.canMovePinned(item.id, by: -1) {
                Button("왼쪽으로 이동") { store.movePinned(item.id, by: -1) }
            }
            if store.canMovePinned(item.id, by: 1) {
                Button("오른쪽으로 이동") { store.movePinned(item.id, by: 1) }
            }
        }
    }

    /// 포인터가 올라와 있거나 이 버튼의 우클릭 메뉴가 열려 있으면 호버 모양을 냅니다.
    private var showsHover: Bool { isHovering || isDragging || FlyoutController.shared.menuOwner == item.id }

    private var fillColor: Color {
        if isPressed { return Theme.swiftUIColor(DesignTokens.buttonPressed) }
        switch (item.isFrontmost, showsHover) {
        case (true, true): return Theme.swiftUIColor(DesignTokens.buttonActiveHover)
        case (true, false): return Theme.swiftUIColor(DesignTokens.buttonActive)
        case (false, true): return Theme.swiftUIColor(DesignTokens.buttonHover)
        case (false, false): return .clear
        }
    }

    private var background: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DesignTokens.radiusSm).fill(fillColor)
            if item.needsAttention {
                RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                    .fill(Theme.swiftUIColor(DesignTokens.attentionBg))
                    .opacity(attentionPhaseOn ? 1 : 0)
            }
            if item.isFrontmost {
                RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                    .strokeBorder(Theme.swiftUIStroke(DesignTokens.buttonStroke), lineWidth: 1)
            }
        }
        .animation(motion(DesignTokens.Motion.fast), value: fillColor)
    }

    private var content: some View {
        HStack(spacing: DesignTokens.space8) {
            icon
            if showsLabel {
                Text(item.label)
                    .font(.system(size: TaskbarMetrics.captionFontSize))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, showsLabel ? paddingX : 0)
        .frame(width: frame.width, height: frame.height, alignment: showsLabel ? .leading : .center)
    }

    private var icon: some View {
        Image(nsImage: store.icon(for: item))
            .resizable()
            .interpolation(.high)
            .macIconFrame(iconSize)
            .opacity(isQuitting ? TaskbarMetrics.quittingIconOpacity : 1)
            .scaleEffect(isPressed ? 0.9 : 1)
            .animation(motion(DesignTokens.Motion.fast), value: isPressed)
            .overlay(alignment: .topLeading) {
                switch BadgeText.display(item.badge) {
                case .none: EmptyView()
                case .dot: BadgeView(text: nil, isCompact: isCompact, iconSize: iconSize)
                case .text(let text): BadgeView(text: text, isCompact: isCompact, iconSize: iconSize)
                }
            }
    }

    /// 주의를 요청한 앱은 맨 앞 앱보다 넓은 빨간 막대를 그립니다. 막대는 깜빡이지 않습니다.
    private var indicator: some View {
        Capsule()
            .fill(Theme.swiftUIColor(indicatorColor))
            .frame(
                width: indicatorWidth,
                height: isCompact ? DesignTokens.indicatorHeightCompact : DesignTokens.indicatorHeight)
            .padding(.bottom, TaskbarMetrics.indicatorBottomInset)
            .animation(motion(DesignTokens.Motion.normal), value: item.isFrontmost)
            .animation(motion(DesignTokens.Motion.normal), value: item.needsAttention)
    }

    private var indicatorWidth: CGFloat {
        if item.needsAttention {
            return isCompact ? DesignTokens.indicatorWidthAttentionCompact : DesignTokens.indicatorWidthAttention
        }
        return item.isFrontmost ? activeIndicatorWidth : DesignTokens.indicatorWidthRest
    }

    private var indicatorColor: ThemedColor {
        if item.needsAttention { return DesignTokens.attentionIndicator }
        return item.isFrontmost ? DesignTokens.accent : DesignTokens.indicatorRest
    }

    /// Windows처럼 사용자가 그 앱으로 전환할 때까지 주의 채움을 투명과 빨강 사이로 되풀이합니다.
    /// 동작 줄이기가 켜져 있으면 깜빡이지 않고 짙은 채로 둡니다.
    private func flashAttention() async {
        attentionPhaseOn = true
        guard item.needsAttention, !Theme.reduceMotion else { return }
        attentionPhaseOn = false
        while !Task.isCancelled {
            withAnimation(.easeOut(duration: TaskbarMetrics.attentionRise)) { attentionPhaseOn = true }
            try? await Task.sleep(for: .seconds(TaskbarMetrics.attentionRise + TaskbarMetrics.attentionHold))
            guard !Task.isCancelled else { break }
            withAnimation(.easeIn(duration: TaskbarMetrics.attentionFall)) { attentionPhaseOn = false }
            try? await Task.sleep(for: .seconds(TaskbarMetrics.attentionFall + TaskbarMetrics.attentionRest))
        }
    }

    private func motion(_ duration: Double) -> Animation? {
        Theme.reduceMotion ? nil : .easeOut(duration: duration)
    }
}

/// 아이콘 오른쪽 위에 겹치는 알림 배지입니다. `text`가 nil이면 점으로 그립니다.
private struct BadgeView: View {
    let text: String?
    let isCompact: Bool
    let iconSize: CGFloat

    private var badgeSize: CGFloat { isCompact ? TaskbarMetrics.badgeSizeCompact : DesignTokens.badgeSize }

    var body: some View {
        Group {
            if let text {
                Text(text)
                    .font(.system(size: isCompact ? TaskbarMetrics.badgeFontSizeCompact : TaskbarMetrics.badgeFontSize, weight: .semibold))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.badgeFg))
                    .padding(.horizontal, isCompact ? TaskbarMetrics.badgePaddingXCompact : TaskbarMetrics.badgePaddingX)
                    .frame(minWidth: badgeSize, minHeight: badgeSize)
                    .background(Capsule().fill(Theme.swiftUIColor(DesignTokens.badgeBg)))
            } else {
                Circle().fill(Theme.swiftUIColor(DesignTokens.badgeBg)).frame(width: TaskbarMetrics.badgeDotSize, height: TaskbarMetrics.badgeDotSize)
            }
        }
        .offset(x: offsetX, y: offsetY)
        .fixedSize()
    }

    private var offsetX: CGFloat {
        text == nil ? iconSize - 6 : iconSize - (isCompact ? 5 : 9)
    }

    private var offsetY: CGFloat {
        text == nil ? -2 : (isCompact ? -4 : -5)
    }
}
