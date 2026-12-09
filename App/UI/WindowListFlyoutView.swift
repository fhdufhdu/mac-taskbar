import SwiftUI
import TaskbarCore

/// 화면 기록 권한이 없을 때 띄우는 창 제목 목록입니다.
struct WindowListFlyoutView: View {
    private static let width: CGFloat = 280

    let model: WindowsFlyoutModel
    let showsHint: Bool
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.appName)
                .font(.system(size: TaskbarMetrics.captionFontSize, weight: .semibold))
                .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
                .lineLimit(1)
                .padding(.horizontal, DesignTokens.space12)
                .frame(height: DesignTokens.menuItemHeight, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                WindowRow(model: model, window: window, isSelected: model.selection == index)
            }
            if showsHint { hint }
        }
        .padding(DesignTokens.space4)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.upArrow) { model.moveSelection(by: -1); return .handled }
        .onKeyPress(.downArrow) { model.moveSelection(by: 1); return .handled }
        .onKeyPress(.return) { model.activateSelected(); return .handled }
        .onKeyPress(.space) { model.activateSelected(); return .handled }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(model.appName) 창 목록")
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: DesignTokens.space4) {
            Rectangle()
                .fill(Theme.swiftUIColor(DesignTokens.divider))
                .frame(height: 1)
            Text("창 미리보기를 보려면 화면 기록 권한을 허용하세요.")
                .font(.system(size: TaskbarMetrics.captionFontSize))
                .foregroundStyle(Theme.swiftUIColor(DesignTokens.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
            Button("권한 설정 열기") {
                ScreenRecordingPermission.openSettings()
                FlyoutController.shared.close()
            }
            .buttonStyle(.plain)
            .font(.system(size: TaskbarMetrics.captionFontSize))
            .foregroundStyle(Theme.swiftUIColor(DesignTokens.accent))
        }
        .padding(.horizontal, DesignTokens.space12)
        .padding(.vertical, DesignTokens.space8)
    }
}

private struct WindowRow: View {
    let model: WindowsFlyoutModel
    let window: WindowInfo
    let isSelected: Bool
    @State private var isHovering = false
    @State private var isPressed = false

    var body: some View {
        Button { model.activate(window) } label: { row }
            .buttonStyle(PressReportingStyle(isPressed: $isPressed))
            .onHover { isHovering = $0 }
            .accessibilityLabel(model.accessibilityTitle(of: window))
    }

    private var row: some View {
        HStack(spacing: DesignTokens.space8) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .opacity(window.isFocused ? 1 : 0)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(window.title)
                .font(.system(size: TaskbarMetrics.bodyFontSize))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if window.isMinimized {
                Text("최소화됨")
                    .font(.system(size: TaskbarMetrics.captionFontSize))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.textSecondary))
            }
        }
        .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
        .padding(.horizontal, DesignTokens.space12)
        .frame(height: DesignTokens.menuItemHeight)
        .background(RoundedRectangle(cornerRadius: DesignTokens.radiusSm).fill(fill))
        .flyoutFocusRing(isSelected, radius: DesignTokens.radiusSm)
        .contentShape(Rectangle())
    }

    private var fill: Color {
        if isPressed { return Theme.swiftUIColor(DesignTokens.itemPressed) }
        return isHovering || isSelected ? Theme.swiftUIColor(DesignTokens.itemHover) : .clear
    }
}
