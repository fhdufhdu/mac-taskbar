import SwiftUI
import TaskbarCore

/// 화면 기록 권한이 있을 때 앱 버튼 위에 띄우는 창 썸네일 카드 목록입니다.
struct ThumbnailFlyoutView: View {
    let model: WindowsFlyoutModel
    let thumbSize: CGSize
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.space8) {
            ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                ThumbnailCard(
                    model: model, window: window, thumbSize: thumbSize, isSelected: model.selection == index)
            }
        }
        .padding(DesignTokens.space4)
        .fixedSize()
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.leftArrow) { model.moveSelection(by: -1); return .handled }
        .onKeyPress(.rightArrow) { model.moveSelection(by: 1); return .handled }
        .onKeyPress(.return) { model.activateSelected(); return .handled }
        .onKeyPress(.space) { model.activateSelected(); return .handled }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(model.appName) 창 미리보기")
    }
}

private struct ThumbnailCard: View {
    let model: WindowsFlyoutModel
    let window: WindowInfo
    let thumbSize: CGSize
    let isSelected: Bool
    @State private var isHovering = false
    @State private var isPressed = false

    private var showsClose: Bool { isHovering || isSelected }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button { model.activate(window) } label: { card }
                .buttonStyle(PressReportingStyle(isPressed: $isPressed))
                .accessibilityLabel(model.accessibilityTitle(of: window))
            CloseButton(title: window.title, isVisible: showsClose) { model.close(window) }
                .padding(DesignTokens.space4)
        }
        .onHover { isHovering = $0 }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: DesignTokens.space4) {
            HStack(spacing: DesignTokens.space8) {
                Image(nsImage: model.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                Text(window.title)
                    .font(.system(size: TaskbarMetrics.captionFontSize))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: DesignTokens.closeSize, height: DesignTokens.closeSize)
            }
            .frame(height: DesignTokens.closeSize)
            thumbnail
        }
        .padding(DesignTokens.space4)
        .frame(width: thumbSize.width + 2 * DesignTokens.space4)
        .background(RoundedRectangle(cornerRadius: DesignTokens.radiusSm).fill(fill))
        .flyoutFocusRing(isSelected, radius: DesignTokens.radiusSm)
        .contentShape(Rectangle())
    }

    private var fill: Color {
        if isPressed { return Theme.swiftUIColor(DesignTokens.itemPressed) }
        return isHovering || isSelected ? Theme.swiftUIColor(DesignTokens.itemHover) : .clear
    }

    private var thumbnail: some View {
        ZStack {
            Theme.swiftUIColor(DesignTokens.thumbPlaceholder)
            if let image = model.thumbnails[window.id], !window.isMinimized {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if window.isMinimized {
                Text("최소화됨")
                    .font(.system(size: TaskbarMetrics.captionFontSize))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.textSecondary))
            }
        }
        .frame(width: thumbSize.width, height: thumbSize.height)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.radiusSm))
        .accessibilityHidden(true)
    }
}

/// 카드 오른쪽 위의 창 닫기 버튼입니다. 포인터나 키보드 선택이 있을 때만 보이고, 접근성에는 항상 있습니다.
private struct CloseButton: View {
    let title: String
    let isVisible: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isHovering ? Theme.swiftUIColor(DesignTokens.badgeFg) : Theme.swiftUIColor(DesignTokens.textPrimary))
                .frame(width: DesignTokens.closeSize, height: DesignTokens.closeSize)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                        .fill(isHovering ? Theme.swiftUIColor(DesignTokens.closeHover) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isVisible ? 1 : 0)
        .onHover { isHovering = $0 }
        .accessibilityLabel("닫기, \(title)")
    }
}

/// 눌림 상태를 알려 주는 단추 모양입니다. 모양은 호출한 쪽이 그립니다.
struct PressReportingStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in isPressed = pressed }
    }
}

extension View {
    /// 키보드로 고른 항목에 바깥 2pt `focus-outer`, 안쪽 1pt `focus-inner` 포커스 링을 그립니다.
    func flyoutFocusRing(_ isOn: Bool, radius: CGFloat) -> some View {
        overlay {
            if isOn {
                ZStack {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(Theme.swiftUIColor(DesignTokens.focusOuter), lineWidth: 2)
                    RoundedRectangle(cornerRadius: max(radius - 2, 0))
                        .strokeBorder(Theme.swiftUIColor(DesignTokens.focusInner), lineWidth: 1)
                        .padding(2)
                }
                .allowsHitTesting(false)
            }
        }
    }
}
