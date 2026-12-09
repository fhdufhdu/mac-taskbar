import AppKit
import Observation
import SwiftUI
import TaskbarCore

/// 한 화면의 작업표시줄이 그릴 내용입니다. 컨트롤러가 값을 채우고 뷰가 읽습니다.
@MainActor @Observable
final class ScreenModel {
    let displayID: CGDirectDisplayID
    private(set) var items: [TaskbarItem] = []
    private(set) var layout: LayoutResult?

    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
    }

    static let trashOwner = "trash"

    /// `frame`은 작업표시줄 안(왼쪽 위 원점) 좌표이고, 화면 좌표로 바꿔 플라이아웃 기준으로 씁니다.
    func placement(frame: CGRect, barHeight: CGFloat) -> (screen: NSScreen, anchor: CGRect, barTop: CGFloat)? {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }) else { return nil }
        let anchor = CGRect(
            x: screen.frame.minX + frame.minX, y: screen.frame.minY + barHeight - frame.maxY,
            width: frame.width, height: frame.height)
        return (screen, anchor, screen.frame.minY + barHeight)
    }

    /// `owner`(앱 버튼의 `id` 또는 `trashOwner`) 버튼 위에 우클릭 메뉴를 엽니다. 우클릭, Control+클릭, 키보드 메뉴 키가 같은 함수를 씁니다.
    /// `keyboard`가 true면 첫 항목을 골라 둡니다.
    func openContextMenu(for owner: String, store: TaskbarStore, keyboard: Bool = false) {
        guard let layout else { return }
        let frame: CGRect
        let entries: [MenuEntry]
        let label: String
        if owner == Self.trashOwner {
            frame = layout.trashFrame
            entries = ContextMenuEntries.trash(store: store)
            label = "휴지통 메뉴"
        } else if let index = items.firstIndex(where: { $0.id == owner }), layout.buttonFrames.indices.contains(index) {
            frame = layout.buttonFrames[index]
            entries = ContextMenuEntries.app(items[index], store: store)
            label = "\(items[index].name) 메뉴"
        } else {
            return
        }
        guard !entries.isEmpty, let place = placement(frame: frame, barHeight: layout.barHeight) else { return }
        FlyoutController.shared.show(
            content: MenuFlyout.makeContent(entries: entries, label: label, owner: owner, keyboard: keyboard),
            anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: .menu, owner: owner)
    }

    func apply(items newItems: [TaskbarItem], layout newLayout: LayoutResult) {
        if items != newItems { items = newItems }
        if layout != newLayout { layout = newLayout }
    }
}

/// 모니터 아래쪽 막대 전체입니다. 배경 재질, 앱 버튼, 구분선, 휴지통을 놓습니다.
struct TaskbarView: View {
    let store: TaskbarStore
    let model: ScreenModel

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack(alignment: .topLeading) {
            background
            if let layout = model.layout {
                ForEach(Array(zip(model.items, layout.buttonFrames)), id: \.0.id) { item, frame in
                    TaskbarButtonView(
                        item: item, frame: frame, labelMode: layout.labelMode, sizeClass: layout.sizeClass,
                        onHoverChange: hoverHandler(for: item, frame: frame, barHeight: layout.barHeight),
                        onShowWindows: { showWindows(item, frame: frame, barHeight: layout.barHeight) },
                        onContextMenu: { model.openContextMenu(for: item.id, store: store) })
                        .offset(x: frame.minX, y: frame.minY)
                }
                Rectangle()
                    .fill(Theme.swiftUIColor(DesignTokens.divider))
                    .frame(width: TaskbarMetrics.dividerWidth, height: TaskbarMetrics.dividerHeight)
                    .offset(x: layout.dividerX, y: (layout.barHeight - TaskbarMetrics.dividerHeight) / 2)
                TrashButtonView(
                    frame: layout.trashFrame, sizeClass: layout.sizeClass,
                    onHoverChange: tooltipHover(owner: ScreenModel.trashOwner, frame: layout.trashFrame, barHeight: layout.barHeight) {
                        store.trash.retryIfDenied()
                        return store.trash.tooltip
                    },
                    onContextMenu: { model.openContextMenu(for: ScreenModel.trashOwner, store: store) })
                    .offset(x: layout.trashFrame.minX, y: layout.trashFrame.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(store)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("작업표시줄")
    }

    /// 실행 중인 앱은 창이 둘 이상이거나(레이블을 숨기면 하나여도) 포인터를 올릴 때 창 플라이아웃을, 실행 중이 아닌 핀은 이름표를 엽니다.
    private func hoverHandler(for item: TaskbarItem, frame: CGRect, barHeight: CGFloat) -> (Bool) -> Void {
        guard item.isRunning else {
            return tooltipHover(owner: item.id, frame: frame, barHeight: barHeight) { item.name }
        }
        let opensPreview = item.windows.count >= 2 || (item.windows.count == 1 && !store.settings.settings.showLabels)
        guard opensPreview else { return { _ in } }
        return hover(owner: item.id, frame: frame, barHeight: barHeight, kind: .preview) { screen in
            WindowsFlyout.makeContent(for: item, store: store, screen: screen, keyboard: false)
        }
    }

    /// 창이 둘 이상인 앱을 클릭했을 때 키보드를 쓸 수 있는 창 플라이아웃을 엽니다.
    private func showWindows(_ item: TaskbarItem, frame: CGRect, barHeight: CGFloat) {
        guard let place = placement(frame: frame, barHeight: barHeight) else { return }
        FlyoutController.shared.show(
            content: WindowsFlyout.makeContent(for: item, store: store, screen: place.screen, keyboard: true),
            anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: .preview, owner: item.id,
            takesKeyFocus: true)
    }

    private func tooltipHover(
        owner: String, frame: CGRect, barHeight: CGFloat, text: @escaping @MainActor () -> String
    ) -> (Bool) -> Void {
        hover(owner: owner, frame: frame, barHeight: barHeight, kind: .tooltip) { screen in
            TooltipView(text: text(), maxWidth: TooltipView.maxLabelWidth(on: screen))
        }
    }

    /// 버튼 위에 포인터가 올라오거나 떠날 때 플라이아웃 열기·닫기를 알리는 함수를 만듭니다.
    private func hover(
        owner: String, frame: CGRect, barHeight: CGFloat, kind: FlyoutKind,
        content: @escaping @MainActor (NSScreen) -> NSView
    ) -> (Bool) -> Void {
        return { isInside in
            guard isInside else {
                FlyoutController.shared.hoverEnded(owner: owner)
                return
            }
            guard let place = placement(frame: frame, barHeight: barHeight) else { return }
            FlyoutController.shared.hoverBegan(
                owner: owner, anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: kind
            ) { content(place.screen) }
        }
    }

    private func placement(frame: CGRect, barHeight: CGFloat) -> (screen: NSScreen, anchor: CGRect, barTop: CGFloat)? {
        model.placement(frame: frame, barHeight: barHeight)
    }

    private var background: some View {
        ZStack(alignment: .top) {
            if Theme.reduceTransparency {
                Theme.swiftUIColor(DesignTokens.taskbarBgSolid)
            } else {
                VisualEffectBackground()
                Theme.swiftUIColor(DesignTokens.taskbarBg)
            }
            Rectangle()
                .fill(Theme.swiftUIStroke(DesignTokens.taskbarStroke))
                .frame(height: 1)
        }
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
