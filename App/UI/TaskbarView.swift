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
            dragX: drag.pointerX, buttonFrames: layout.buttonFrames, pinnedCount: items.filter(\.isPinned).count,
            pinDividerX: layout.pinDividerX, trashDividerX: layout.dividerX)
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
        let maxX = max(minX, layout.appAreaEnd - width)
        frames[from].origin.x = min(max(drag.startFrame.minX + drag.translationX, minX), maxX)
        guard let target = dropIndex else { return frames }
        var order = Array(items.indices).filter { $0 != from }
        order.insert(from, at: min(target > from ? target - 1 : target, order.count))
        let pinnedCount = items.filter(\.isPinned).count
        var x = minX
        for (slot, index) in order.enumerated() {
            if index != from { frames[index].origin.x = x }
            // 구분선 자리는 끄는 동안에도 그대로 두므로, 고정 칸 수만큼 지난 뒤의 간격이 구분선 폭입니다.
            let hasDivider = layout.pinDividerX != nil && slot == pinnedCount - 1
            x += layout.buttonFrames[index].width + (hasDivider ? TaskbarLayout.dividerSpan : TaskbarLayout.buttonGap)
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

    // MARK: 키보드 포커스

    /// 키보드 포커스를 받을 수 있는 `id` 순서입니다. 앱 버튼 뒤에 휴지통이 옵니다.
    /// 앱 영역 밖으로 넘쳐 잘린 버튼은 뺍니다.
    private var focusOrder: [String] {
        guard let layout else { return items.map(\.id) + [Self.trashOwner] }
        return items.indices.filter { !layout.isButtonClipped(at: $0) }.map { items[$0].id } + [Self.trashOwner]
    }

    /// 키보드로 작업표시줄을 쓰는 중이면 true입니다.
    private(set) var isKeyboardActive = false
    /// 키보드 포커스가 있는 버튼의 `id`(휴지통은 `trashOwner`)입니다. 키보드를 쓰지 않을 때는 nil입니다.
    private(set) var focusedID: String?

    func isFocused(_ id: String) -> Bool { isKeyboardActive && focusedID == id }

    /// 첫 버튼에 포커스를 두고 키보드 조작을 시작합니다.
    func enterKeyboard(store: TaskbarStore) {
        isKeyboardActive = true
        focusedID = focusOrder.first
        syncFocusFlyout(store: store)
    }

    func leaveKeyboard() {
        guard isKeyboardActive else { return }
        isKeyboardActive = false
        focusedID = nil
        FlyoutController.shared.close()
    }

    /// 포커스를 `delta`칸 옮기고, 실행 중이 아닌 핀과 휴지통이면 이름표를 보입니다.
    func moveFocus(by delta: Int, store: TaskbarStore) {
        let order = focusOrder
        let current = focusedID.flatMap { order.firstIndex(of: $0) }
        guard let next = TaskbarFocus.moved(from: current, by: delta, count: order.count) else { return }
        focusedID = order[next]
        syncFocusFlyout(store: store)
    }

    /// 포커스가 있는 고정 앱을 `offset`칸 옮깁니다. 포커스는 같은 버튼에 남습니다.
    func moveFocusedPin(by offset: Int, store: TaskbarStore) {
        guard let focusedID, focusedID != Self.trashOwner else { return }
        store.movePinned(focusedID, by: offset)
    }

    /// 포커스가 있는 버튼을 클릭한 것과 같게 동작합니다.
    func activateFocused(store: TaskbarStore) {
        guard let focusedID else { return }
        activate(focusedID, store: store)
    }

    /// `owner` 버튼을 클릭한 것과 같게 동작합니다. 키보드와 보조 기술의 기본 동작이 씁니다.
    func activate(_ owner: String, store: TaskbarStore) {
        FlyoutController.shared.close()
        if owner == Self.trashOwner {
            store.trash.openTrash()
        } else if let item = items.first(where: { $0.id == owner }) {
            store.click(item)
        }
    }

    /// 포커스가 있는 실행 중인 앱의 창 미리보기를 엽니다.
    func openPreviewForFocused(store: TaskbarStore) {
        guard let item = items.first(where: { $0.id == focusedID }), item.isRunning, !item.windows.isEmpty else { return }
        showWindows(item, store: store)
    }

    func openContextMenuForFocused(store: TaskbarStore) {
        guard let focusedID else { return }
        openContextMenu(for: focusedID, store: store, keyboard: true)
    }

    /// 창 플라이아웃을 키보드를 쓸 수 있게 엽니다.
    func showWindows(_ item: TaskbarItem, store: TaskbarStore) {
        guard let layout, let index = items.firstIndex(where: { $0.id == item.id }),
              layout.buttonFrames.indices.contains(index),
              let place = placement(frame: layout.buttonFrames[index], barHeight: layout.barHeight) else { return }
        FlyoutController.shared.show(
            content: WindowsFlyout.makeContent(for: item, store: store, screen: place.screen, keyboard: true),
            anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: .preview, owner: item.id,
            takesKeyFocus: true)
    }

    /// 포커스가 옮겨 간 버튼에 맞는 플라이아웃으로 바꿉니다. 실행 중이 아닌 핀과 휴지통은 이름표, 나머지는 닫습니다.
    private func syncFocusFlyout(store: TaskbarStore) {
        guard let layout, let focusedID else { return }
        let frame: CGRect
        let text: String
        if focusedID == Self.trashOwner {
            store.trash.retryIfDenied()
            frame = layout.trashFrame
            text = store.trash.tooltip
        } else if let index = items.firstIndex(where: { $0.id == focusedID }), !items[index].isRunning,
                  layout.buttonFrames.indices.contains(index) {
            frame = layout.buttonFrames[index]
            text = items[index].name
        } else {
            FlyoutController.shared.close()
            return
        }
        guard let place = placement(frame: frame, barHeight: layout.barHeight) else { return }
        FlyoutController.shared.showTooltip(
            text: text, anchor: place.anchor, barTop: place.barTop, on: place.screen, owner: focusedID)
    }

    func apply(items newItems: [TaskbarItem], layout newLayout: LayoutResult) {
        if isKeyboardActive {
            let oldOrder = focusOrder
            let oldIndex = focusedID.flatMap { oldOrder.firstIndex(of: $0) }
            if items != newItems { items = newItems }
            if layout != newLayout { layout = newLayout }
            focusedID = TaskbarFocus.restored(id: focusedID, in: focusOrder, previousIndex: oldIndex)
        } else {
            if items != newItems { items = newItems }
            if layout != newLayout { layout = newLayout }
        }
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
                ZStack(alignment: .topLeading) {
                    ForEach(Array(zip(model.items, frames)), id: \.0.id) { item, frame in
                        let isDragged = model.drag?.id == item.id
                        TaskbarButtonView(
                            item: item, frame: frame, isDragging: isDragged, isFocused: model.isFocused(item.id),
                            labelMode: layout.labelMode, sizeClass: layout.sizeClass,
                            isClipped: layout.isButtonClipped(at: model.items.firstIndex { $0.id == item.id } ?? -1),
                            onHoverChange: hoverHandler(for: item, frame: frame, barHeight: layout.barHeight),
                            onActivate: { model.activate(item.id, store: store) },
                            onContextMenu: { model.openContextMenu(for: item.id, store: store) },
                            onDragChange: { model.dragChanged(id: item.id, translationX: $0, pointerX: $1) },
                            onDragEnd: { withAnimation(reorderAnimation) { model.dragEnded(store: store) } })
                            .offset(x: frame.minX, y: frame.minY - (isDragged ? TaskbarMetrics.dragLift : 0))
                            .zIndex(isDragged ? 1 : 0)
                            .onDisappear { model.dragCancelled(id: item.id) }
                            .animation(isDragged ? nil : reorderAnimation, value: frame.minX)
                    }
                    if let pinDividerX = layout.pinDividerX {
                        divider(x: pinDividerX, barHeight: layout.barHeight)
                    }
                }
                .frame(width: max(layout.appAreaEnd, 0), height: layout.barHeight, alignment: .topLeading)
                .clipShape(AppAreaClip())
                if let dividerX = layout.dividerX {
                    divider(x: dividerX, barHeight: layout.barHeight)
                }
                TrashButtonView(
                    frame: layout.trashFrame, isFocused: model.isFocused(ScreenModel.trashOwner), sizeClass: layout.sizeClass,
                    onHoverChange: tooltipHover(owner: ScreenModel.trashOwner, frame: layout.trashFrame, barHeight: layout.barHeight) {
                        store.trash.retryIfDenied()
                        return store.trash.tooltip
                    },
                    onActivate: { model.activate(ScreenModel.trashOwner, store: store) },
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

    /// 읽어 주지 않는 장식 구분선입니다.
    private func divider(x: CGFloat, barHeight: CGFloat) -> some View {
        Rectangle()
            .fill(Theme.swiftUIColor(DesignTokens.divider))
            .frame(width: TaskbarLayout.dividerWidth, height: TaskbarMetrics.dividerHeight)
            .offset(x: x, y: (barHeight - TaskbarMetrics.dividerHeight) / 2)
            .accessibilityHidden(true)
    }

    private var reorderAnimation: Animation? {
        Theme.reduceMotion ? nil : .timingCurve(0.1, 0.9, 0.2, 1, duration: DesignTokens.Motion.reorder)
    }

    /// 창이 있는 실행 중인 앱은 포인터를 올릴 때 창 플라이아웃을, 창이 없는 앱과 실행 중이 아닌 핀은 이름표를 엽니다.
    /// 실행 중인 앱 버튼 위에서는 Q 키로 앱을 종료할 수 있습니다.
    private func hoverHandler(for item: TaskbarItem, frame: CGRect, barHeight: CGFloat) -> (Bool) -> Void {
        let flyoutHover: (Bool) -> Void
        if item.isRunning, !item.windows.isEmpty {
            let delay = Double(store.settings.settings.previewDelayMs) / 1000
            flyoutHover = hover(owner: item.id, frame: frame, barHeight: barHeight, kind: .preview, delay: delay) { screen in
                WindowsFlyout.makeContent(for: item, store: store, screen: screen, keyboard: false)
            }
        } else {
            flyoutHover = tooltipHover(owner: item.id, frame: frame, barHeight: barHeight) { item.name }
        }
        guard item.isRunning else { return flyoutHover }
        let keyOwner = "button:\(item.id)"
        return { isInside in
            flyoutHover(isInside)
            if isInside, model.drag == nil {
                HoverKeyTap.shared.enter(.init(owner: keyOwner, kind: .appButton) { [store] action in
                    guard action == .quitApp else { return }
                    store.pids(for: item).forEach { AppActions.quit(pid: $0, force: false) }
                })
            } else {
                HoverKeyTap.shared.leave(owner: keyOwner)
            }
        }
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
        delay: TimeInterval = DesignTokens.Motion.hoverDelay,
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
                owner: owner, anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: kind, delay: delay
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

/// 앱 영역 밖으로 넘친 버튼을 잘라 냅니다. 끄는 버튼이 뜨는 높이만큼 위쪽은 열어 둡니다.
private struct AppAreaClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY - TaskbarMetrics.dragLift, width: rect.width,
                    height: rect.height + TaskbarMetrics.dragLift))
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
