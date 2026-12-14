import SwiftUI
import TaskbarCore

/// 작업표시줄 오른쪽 끝의 휴지통 버튼 모양입니다.
struct TrashButtonView: View {
    @Environment(TaskbarStore.self) private var store
    let frame: CGRect
    let sizeClass: SizeClass
    /// 포인터가 버튼 위로 들어오면 true, 나가면 false로 부릅니다.
    let onHoverChange: (Bool) -> Void
    /// 휴지통을 엽니다. 키보드와 보조 기술의 기본 동작이 씁니다.
    let onActivate: () -> Void
    /// 우클릭이나 Control+클릭으로 우클릭 메뉴를 엽니다.
    let onContextMenu: () -> Void
    @State private var isHovering = false
    @State private var isDropTargeted = false

    /// 포인터가 올라와 있거나 휴지통 우클릭 메뉴가 열려 있으면 호버 모양을 냅니다.
    private var showsHover: Bool { isHovering || FlyoutController.shared.menuOwner == ScreenModel.trashOwner }

    private var backgroundColor: Color {
        showsHover ? Theme.swiftUIColor(DesignTokens.buttonHover) : .clear
    }

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack {
            ButtonCardsView(count: showsHover && !isDropTargeted ? 1 : 0, fill: isDropTargeted ? .clear : backgroundColor)
                .animation(Theme.reduceMotion ? nil : .easeOut(duration: DesignTokens.Motion.fast), value: showsHover)
            if isDropTargeted {
                RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                    .fill(Theme.swiftUIColor(DesignTokens.accentSubtle))
                    .strokeBorder(Theme.swiftUIColor(DesignTokens.accent), lineWidth: 1)
            }
            let iconSize = sizeClass == .compact ? DesignTokens.iconSizeCompact : DesignTokens.iconSize
            Image(nsImage: store.trash.icon)
                .resizable()
                .interpolation(.high)
                .macIconFrame(iconSize)
                .accessibilityHidden(true)
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .overlay { ContextMenuTrigger(onOpen: onContextMenu) }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            store.trash.moveToTrash(files)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .onTapGesture { open() }
        .onHover {
            isHovering = $0
            onHoverChange($0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("휴지통")
        .accessibilityValue(store.trash.accessibilityValue ?? "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onActivate() }
        .accessibilityAction(.showMenu) { onContextMenu() }
    }

    /// 열려 있는 플라이아웃을 닫고 휴지통을 엽니다.
    private func open() {
        FlyoutController.shared.close()
        store.trash.openTrash()
    }
}
