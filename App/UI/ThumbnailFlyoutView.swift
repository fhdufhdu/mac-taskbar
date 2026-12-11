import SwiftUI
import TaskbarCore

/// 화면 기록 권한이 있을 때 앱 버튼 위에 띄우는 창 썸네일 카드 목록입니다.
struct ThumbnailFlyoutView: View {
    let model: WindowsFlyoutModel

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.space8) {
            ForEach(model.windows) { window in
                ThumbnailCard(model: model, window: window, thumbSize: model.thumbSize)
            }
        }
        .padding(DesignTokens.space4)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(model.appName) 창 미리보기")
    }
}

private struct ThumbnailCard: View {
    let model: WindowsFlyoutModel
    let window: WindowInfo
    /// 썸네일이 들어갈 수 있는 가장 큰 상자입니다.
    let thumbSize: CGSize
    @State private var isHovering = false
    @State private var isPressed = false

    /// 머리줄(아이콘, 제목, 닫기 버튼)이 들어갈 카드 안쪽 최소 너비입니다.
    private static let minContentWidth: CGFloat = 120

    /// `thumbSize` 안에 창 비율대로 맞춘 썸네일 크기입니다. 최소화된 창은 마지막 이미지의 비율을 따르고,
    /// 비율을 알 수 없으면 `thumbSize` 그대로입니다.
    private var imageSize: CGSize {
        let image = model.thumbnails[window.id]
        let size = window.isMinimized
            ? image.map { CGSize(width: $0.width, height: $0.height) }
            : window.frame?.size
        guard let size, size.width > 0, size.height > 0 else { return thumbSize }
        let scale = min(thumbSize.width / size.width, thumbSize.height / size.height)
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button { model.activate(window) } label: { card }
                .buttonStyle(PressReportingStyle(isPressed: $isPressed))
                .accessibilityLabel(model.accessibilityTitle(of: window))
                .accessibilityAddTraits(window.isFocused ? .isSelected : [])
                .accessibilityAction(named: "닫기") { model.close(window) }
            CloseButton(title: window.title, isVisible: isHovering) { model.close(window) }
                .padding(DesignTokens.space4)
        }
        .onHover {
            isHovering = $0
            model.hoverChanged($0, window: window)
        }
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
                .frame(maxWidth: .infinity)
        }
        .padding(DesignTokens.space4)
        .frame(width: max(imageSize.width, Self.minContentWidth) + 2 * DesignTokens.space4)
        .background(RoundedRectangle(cornerRadius: DesignTokens.radiusSm).fill(fill))
        .contentShape(Rectangle())
    }

    private var fill: Color {
        if isPressed { return Theme.swiftUIColor(DesignTokens.itemPressed) }
        return isHovering ? Theme.swiftUIColor(DesignTokens.itemHover) : .clear
    }

    private var thumbnail: some View {
        ZStack {
            Theme.swiftUIColor(DesignTokens.thumbPlaceholder)
            if let image = model.thumbnails[window.id] {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if window.isMinimized {
                Image(nsImage: model.icon)
                    .resizable()
                    .macIconFrame(TaskbarMetrics.minimizedThumbIconSize)
            }
        }
        .frame(width: imageSize.width, height: imageSize.height)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.radiusSm))
        .accessibilityHidden(true)
    }
}

/// 카드 오른쪽 위의 창 닫기 버튼입니다. 포인터가 카드 위에 있을 때만 보이고, 접근성에는 항상 있습니다.
private struct CloseButton: View {
    let title: String
    let isVisible: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isHovering ? Theme.swiftUIColor(DesignTokens.closeHoverFg) : Theme.swiftUIColor(DesignTokens.textPrimary))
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
