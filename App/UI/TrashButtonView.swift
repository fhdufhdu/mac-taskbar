import SwiftUI
import TaskbarCore

/// 작업표시줄 오른쪽 끝의 휴지통 버튼 모양입니다.
struct TrashButtonView: View {
    @Environment(TaskbarStore.self) private var store
    let frame: CGRect
    let sizeClass: SizeClass
    /// 포인터가 버튼 위로 들어오면 true, 나가면 false로 부릅니다.
    let onHoverChange: (Bool) -> Void
    @State private var isHovering = false

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack {
            RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                .fill(isHovering ? Theme.swiftUIColor(DesignTokens.buttonHover) : .clear)
                .animation(Theme.reduceMotion ? nil : .easeOut(duration: DesignTokens.Motion.fast), value: isHovering)
            Image(systemName: "trash")
                .font(.system(size: DesignTokens.iconSizeSmall))
                .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("휴지통")
        .accessibilityAddTraits(.isButton)
    }
}
