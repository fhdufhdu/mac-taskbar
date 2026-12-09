import SwiftUI
import TaskbarCore

/// 작업표시줄 오른쪽 끝의 휴지통 버튼 모양입니다.
struct TrashButtonView: View {
    @Environment(TaskbarStore.self) private var store
    let frame: CGRect
    let sizeClass: SizeClass
    /// 포인터가 버튼 위로 들어오면 true, 나가면 false로 부릅니다.
    let onHoverChange: (Bool) -> Void
    /// 우클릭이나 Control+클릭으로 우클릭 메뉴를 엽니다.
    let onContextMenu: () -> Void
    @State private var isHovering = false

    /// 포인터가 올라와 있거나 휴지통 우클릭 메뉴가 열려 있으면 호버 모양을 냅니다.
    private var showsHover: Bool { isHovering || FlyoutController.shared.menuOwner == ScreenModel.trashOwner }

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack {
            RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                .fill(showsHover ? Theme.swiftUIColor(DesignTokens.buttonHover) : .clear)
                .animation(Theme.reduceMotion ? nil : .easeOut(duration: DesignTokens.Motion.fast), value: showsHover)
            Image(systemName: "trash")
                .font(.system(size: DesignTokens.iconSizeSmall))
                .foregroundStyle(Theme.swiftUIColor(DesignTokens.textPrimary))
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .overlay { ContextMenuTrigger(onOpen: onContextMenu) }
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("휴지통")
        .accessibilityAddTraits(.isButton)
    }
}
