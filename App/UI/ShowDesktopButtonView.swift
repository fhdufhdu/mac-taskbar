import SwiftUI
import TaskbarCore

/// 작업표시줄 맨 오른쪽 끝의 바탕화면 보기 버튼입니다. 왼쪽에 짧은 세로선만 있는 가는 막대 모양입니다.
struct ShowDesktopButtonView: View {
    let frame: CGRect
    /// 포인터가 버튼 위로 들어오면 true, 나가면 false로 부릅니다.
    let onHoverChange: (Bool) -> Void
    /// 바탕화면 보기를 켜거나 끕니다. 클릭, 키보드, 보조 기술의 기본 동작이 씁니다.
    let onActivate: () -> Void
    @State private var isHovering = false

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(isHovering ? Theme.swiftUIColor(DesignTokens.buttonHover) : .clear)
                .animation(Theme.reduceMotion ? nil : .easeOut(duration: DesignTokens.Motion.fast), value: isHovering)
            Rectangle()
                .fill(Theme.swiftUIColor(DesignTokens.divider))
                .frame(width: TaskbarLayout.dividerWidth, height: TaskbarMetrics.dividerHeight)
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .onTapGesture { onActivate() }
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("바탕화면 보기")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onActivate() }
    }
}
