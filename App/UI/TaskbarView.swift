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

    /// 끌고 있는 버튼입니다. `pointerX`는 막대 안 좌표입니다.
    struct Drag: Equatable {
        let id: String
        let startFrame: CGRect
        var translationX: CGFloat
        var pointerX: CGFloat
    }
    private(set) var drag: Drag?

    /// 끄는 동안 놓을 자리입니다. 고정 영역 밖이면 nil입니다.
    var dropIndex: Int? {
        guard let drag, let layout else { return nil }
        return PinList.dropIndex(
            dragX: drag.pointerX, buttonFrames: layout.buttonFrames, pinnedCount: items.filter(\.isPinned).count)
    }

    func dragChanged(id: String, translationX: CGFloat, pointerX: CGFloat) {
        guard let layout, let index = items.firstIndex(where: { $0.id == id }),
              layout.buttonFrames.indices.contains(index) else { return }
        drag = Drag(id: id, startFrame: layout.buttonFrames[index], translationX: translationX, pointerX: pointerX)
    }

    /// 끌기를 끝냅니다. 고정 영역 안이면 `store.pins`를 바꾸고, 밖이면 아무것도 바꾸지 않아 버튼이 원래 자리로 돌아갑니다.
    func dragEnded(store: TaskbarStore) {
        guard let drag else { return }
        let target = dropIndex
        self.drag = nil
        if let target, items.contains(where: { $0.id == drag.id }) {
            store.dropOnPins(drag.id, atInsertionIndex: target)
        }
    }

    /// 끌기를 아무것도 바꾸지 않고 끝냅니다.
    func dragCancelled(id: String) {
        if drag?.id == id { drag = nil }
    }

    /// 끄는 중이면 놓을 자리를 반영한 버튼 프레임입니다. 끄는 버튼은 포인터를 따라 앱 영역 안에서 움직입니다.
    func displayFrames(for layout: LayoutResult) -> [CGRect] {
        guard let drag, let from = items.firstIndex(where: { $0.id == drag.id }),
              layout.buttonFrames.indices.contains(from) else { return layout.buttonFrames }
        var frames = layout.buttonFrames
        let width = frames[from].width
        let minX = layout.buttonFrames.first?.minX ?? 0
        let maxX = max(minX, layout.dividerX - DesignTokens.space4 - width)
        frames[from].origin.x = min(max(drag.startFrame.minX + drag.translationX, minX), maxX)
        guard let target = dropIndex else { return frames }
        var order = Array(items.indices).filter { $0 != from }
        order.insert(from, at: min(target > from ? target - 1 : target, order.count))
        var x = minX
        for index in order {
            if index != from { frames[index].origin.x = x }
            x += layout.buttonFrames[index].width + TaskbarLayout.buttonGap
        }
        return frames
    }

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
        if let drag {
            let index = newItems.firstIndex { $0.id == drag.id }
            let frame = index.flatMap { newLayout.buttonFrames.indices.contains($0) ? newLayout.buttonFrames[$0] : nil }
            if frame != drag.startFrame { self.drag = nil }
        }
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
                let frames = model.displayFrames(for: layout)
                ForEach(Array(zip(model.items, frames)), id: \.0.id) { item, frame in
                    let isDragged = model.drag?.id == item.id
                    TaskbarButtonView(
                        item: item, frame: frame, isDragging: isDragged, labelMode: layout.labelMode, sizeClass: layout.sizeClass,
                        onHoverChange: hoverHandler(for: item, frame: frame, barHeight: layout.barHeight),
                        onShowWindows: { showWindows(item, frame: frame, barHeight: layout.barHeight) },
                        onContextMenu: { model.openContextMenu(for: item.id, store: store) },
                        onDragChange: { model.dragChanged(id: item.id, translationX: $0, pointerX: $1) },
                        onDragEnd: { withAnimation(reorderAnimation) { model.dragEnded(store: store) } })
                        .offset(x: frame.minX, y: frame.minY - (isDragged ? TaskbarMetrics.dragLift : 0))
                        .zIndex(isDragged ? 1 : 0)
                        .onDisappear { model.dragCancelled(id: item.id) }
                        .animation(isDragged ? nil : reorderAnimation, value: frame.minX)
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
        .coordinateSpace(name: Self.barSpace)
        .environment(store)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("작업표시줄")
    }

    static let barSpace = "taskbar-bar"

    private var reorderAnimation: Animation? {
        Theme.reduceMotion ? nil : .timingCurve(0.1, 0.9, 0.2, 1, duration: DesignTokens.Motion.reorder)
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
            guard model.drag == nil else { return }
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
