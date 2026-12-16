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
    static let showDesktopOwner = "show-desktop"

    /// 우클릭 메뉴 요청 번호입니다. 새 요청이 오면 기다리던 요청은 버려집니다.
    private var menuRequest = 0
    private var pendingMenuGuard: PendingMenuGuard?

    /// 앱 단추와 그 앱의 창 단추가 이어진 묶음의 `items` 인덱스 범위입니다. 앱마다 하나씩입니다.
    private var appGroups: [Range<Int>] {
        var groups: [Range<Int>] = []
        for (index, item) in items.enumerated() {
            if let last = groups.last, items[last.lowerBound].appID == item.appID {
                groups[groups.count - 1] = last.lowerBound..<(index + 1)
            } else {
                groups.append(index..<(index + 1))
            }
        }
        return groups
    }

    private func groupFrame(_ group: Range<Int>, in frames: [CGRect]) -> CGRect {
        frames[group].dropFirst().reduce(frames[group.lowerBound]) { $0.union($1) }
    }

    /// 끌고 있는 앱 묶음입니다. `id`는 묶음의 `appID`입니다. `pointerX`는 막대 안 좌표입니다.
    struct Drag: Equatable {
        let id: String
        let startFrame: CGRect
        var translationX: CGFloat
        var pointerX: CGFloat
    }
    private(set) var drag: Drag?

    /// 끄는 동안 놓을 자리입니다. 고정한 앱 사이의 순번이며, 고정 영역 밖이면 nil입니다.
    var dropIndex: Int? {
        guard let drag, let layout, layout.buttonFrames.count == items.count else { return nil }
        let groups = appGroups
        return PinList.dropIndex(
            dragX: drag.pointerX, buttonFrames: groups.map { groupFrame($0, in: layout.buttonFrames) },
            pinnedCount: groups.filter { items[$0.lowerBound].isPinned }.count,
            pinDividerX: layout.pinDividerX, trashDividerX: layout.dividerX)
    }

    func dragChanged(id: String, translationX: CGFloat, pointerX: CGFloat) {
        guard let layout, layout.buttonFrames.count == items.count,
              let group = appGroups.first(where: { items[$0.lowerBound].appID == id }) else { return }
        drag = Drag(id: id, startFrame: groupFrame(group, in: layout.buttonFrames),
                    translationX: translationX, pointerX: pointerX)
    }

    /// 끌기를 끝냅니다. 고정 영역 안이면 `store.pins`를 바꾸고, 밖이면 아무것도 바꾸지 않아 버튼이 원래 자리로 돌아갑니다.
    func dragEnded(store: TaskbarStore) {
        guard let drag else { return }
        let target = dropIndex
        self.drag = nil
        if let target, items.contains(where: { $0.appID == drag.id }) {
            store.dropOnPins(drag.id, atInsertionIndex: target)
        }
    }

    /// 끌기를 아무것도 바꾸지 않고 끝냅니다.
    func dragCancelled(id: String) {
        if drag?.id == id { drag = nil }
    }

    /// 끄는 중이면 놓을 자리를 반영한 버튼 프레임입니다. 끄는 앱 묶음은 포인터를 따라 앱 영역 안에서 함께 움직입니다.
    func displayFrames(for layout: LayoutResult) -> [CGRect] {
        let groups = appGroups
        guard let drag, layout.buttonFrames.count == items.count,
              let from = groups.firstIndex(where: { items[$0.lowerBound].appID == drag.id }) else { return layout.buttonFrames }
        var frames = layout.buttonFrames
        let originalFrames = groups.map { groupFrame($0, in: layout.buttonFrames) }
        func place(_ groupIndex: Int, atX x: CGFloat) {
            let shift = x - originalFrames[groupIndex].minX
            for index in groups[groupIndex] { frames[index].origin.x = layout.buttonFrames[index].minX + shift }
        }
        let width = originalFrames[from].width
        let minX = layout.buttonFrames.first?.minX ?? 0
        let maxX = max(minX, layout.appAreaEnd - width)
        place(from, atX: min(max(drag.startFrame.minX + drag.translationX, minX), maxX))
        guard let target = dropIndex else { return frames }
        var order = Array(groups.indices).filter { $0 != from }
        order.insert(from, at: min(target > from ? target - 1 : target, order.count))
        let pinnedCount = groups.filter { items[$0.lowerBound].isPinned }.count
        var x = minX
        for (slot, groupIndex) in order.enumerated() {
            if groupIndex != from { place(groupIndex, atX: x) }
            // 구분선 자리는 끄는 동안에도 그대로 두므로, 고정 앱 수만큼 지난 뒤의 간격이 구분선 폭입니다.
            let hasDivider = layout.pinDividerX != nil && slot == pinnedCount - 1
            x += originalFrames[groupIndex].width + (hasDivider ? TaskbarLayout.dividerSpan : TaskbarLayout.buttonGap)
        }
        return frames
    }

    private var screen: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
    }

    /// 창 단추면 그 창이 속한 앱 단추를, 앱 단추면 자기 자신을 돌려줍니다. 우클릭 메뉴가 앱 메뉴를 열 때 씁니다.
    private func appItem(for button: TaskbarItem, store: TaskbarStore) -> TaskbarItem {
        screen.flatMap { store.appItem(for: button, on: $0) } ?? button
    }

    /// `frame`은 작업표시줄 안(왼쪽 위 원점) 좌표이고, 화면 좌표로 바꿔 플라이아웃 기준으로 씁니다.
    func placement(frame: CGRect, barHeight: CGFloat) -> (screen: NSScreen, anchor: CGRect, barTop: CGFloat)? {
        guard let screen else { return nil }
        let anchor = CGRect(
            x: screen.frame.minX + frame.minX, y: screen.frame.minY + barHeight - frame.maxY,
            width: frame.width, height: frame.height)
        return (screen, anchor, screen.frame.minY + barHeight)
    }

    /// `owner`(버튼의 `id` 또는 `trashOwner`) 버튼 위에 우클릭 메뉴를 엽니다. 우클릭, Control+클릭, 보조 기술의 메뉴 동작이 같은 함수를 씁니다.
    /// 실행 중인 앱은 "새 창" 항목을 찾는 동안(최대 300ms) 기다린 뒤 메뉴를 보입니다. 그동안 다른 메뉴 요청, 클릭, Esc가 있으면 이 요청은 버립니다.
    func openContextMenu(for owner: String, store: TaskbarStore) {
        guard let layout else { return }
        menuRequest += 1
        let request = menuRequest
        pendingMenuGuard?.finish()
        pendingMenuGuard = nil
        if owner == Self.trashOwner {
            presentMenu(entries: ContextMenuEntries.trash(store: store), label: "휴지통 메뉴", owner: owner, frame: layout.trashFrame)
        } else if let index = items.firstIndex(where: { $0.id == owner }), layout.buttonFrames.indices.contains(index) {
            let item = appItem(for: items[index], store: store)
            let frame = layout.buttonFrames[index]
            guard item.isRunning, let pid = store.pids(for: item).first else {
                presentMenu(entries: ContextMenuEntries.app(item, store: store, newWindow: nil), label: "\(item.name) 메뉴", owner: owner, frame: frame)
                return
            }
            if let cached = NewWindowMenu.cached(pid: pid) {
                presentMenu(entries: ContextMenuEntries.app(item, store: store, newWindow: cached), label: "\(item.name) 메뉴", owner: owner, frame: frame)
                return
            }
            let pending = PendingMenuGuard()
            pendingMenuGuard = pending
            Task { @MainActor [weak self] in
                let element = await NewWindowMenu.lookup(pid: pid)
                guard let self else {
                    pending.finish()
                    return
                }
                // 이 요청이 아직 현재 요청이면(취소됐더라도) 감시를 끝냅니다. 새 요청이 왔으면 그쪽에서 이미 끝냈습니다.
                if request == menuRequest {
                    pending.finish()
                    pendingMenuGuard = nil
                }
                guard request == menuRequest, !pending.isCancelled else { return }
                guard let layout = self.layout, let index = items.firstIndex(where: { $0.id == owner }),
                      layout.buttonFrames.indices.contains(index) else { return }
                presentMenu(
                    entries: ContextMenuEntries.app(appItem(for: items[index], store: store), store: store, newWindow: element),
                    label: "\(items[index].name) 메뉴", owner: owner, frame: layout.buttonFrames[index])
            }
        }
    }

    private func presentMenu(entries: [MenuEntry], label: String, owner: String, frame: CGRect) {
        guard !entries.isEmpty, let layout, let place = placement(frame: frame, barHeight: layout.barHeight) else { return }
        FlyoutController.shared.show(
            content: MenuFlyout.makeContent(entries: entries, label: label, owner: owner, keyboard: false),
            anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: .menu, owner: owner)
    }

    /// `owner` 버튼을 클릭한 것과 같게 동작합니다. 보조 기술의 기본 동작이 씁니다.
    func activate(_ owner: String, store: TaskbarStore) {
        FlyoutController.shared.close()
        if owner == Self.trashOwner {
            store.trash.openTrash()
        } else if owner == Self.showDesktopOwner {
            ShowDesktop.toggle()
        } else if let item = items.first(where: { $0.id == owner }) {
            store.click(item)
        }
    }

    /// `runningIDs`는 화면과 상관없이 실행 중인 모든 앱 버튼의 id입니다.
    func apply(items newItems: [TaskbarItem], layout newLayout: LayoutResult, runningIDs: Set<String>) {
        if items != newItems { items = newItems }
        if layout != newLayout { layout = newLayout }
        HoverKeyTap.shared.clearButtonTarget(unlessRunning: runningIDs)
        if let hovered = HoverKeyTap.shared.buttonTargetItemID(on: displayID) {
            if let index = newItems.firstIndex(where: { $0.id == hovered }) {
                if let layout, layout.buttonFrames.indices.contains(index),
                   let anchor = placement(frame: layout.buttonFrames[index], barHeight: layout.barHeight)?.anchor {
                    HoverKeyTap.shared.clearButtonTarget(itemID: hovered, unlessAnchor: anchor)
                }
            } else {
                HoverKeyTap.shared.clearButtonTarget(itemID: hovered)
            }
        }
        if let drag {
            let group = newLayout.buttonFrames.count == items.count
                ? appGroups.first { items[$0.lowerBound].appID == drag.id } : nil
            let frame = group.map { groupFrame($0, in: newLayout.buttonFrames) }
            if frame != drag.startFrame { self.drag = nil }
        }
    }
}

/// 모니터 아래쪽 막대 전체입니다. 배경 재질, 앱 버튼, 구분선, 휴지통, 바탕화면 보기 버튼을 놓습니다.
struct TaskbarView: View {
    let store: TaskbarStore
    let model: ScreenModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack(alignment: .topLeading) {
            background
            if let layout = model.layout {
                let frames = model.displayFrames(for: layout)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(zip(model.items, frames)), id: \.0.id) { item, frame in
                        let isDragged = model.drag?.id == item.appID
                        TaskbarButtonView(
                            item: item, frame: frame, isDragging: isDragged,
                            labelMode: layout.labelMode, sizeClass: layout.sizeClass,
                            isClipped: layout.isButtonClipped(at: model.items.firstIndex { $0.id == item.id } ?? -1),
                            isPreviewOpen: {
                                FlyoutController.shared.isPreviewOpen(owner: item.appID, buttonID: item.id, on: model.displayID)
                            },
                            onHoverChange: hoverHandler(for: item, frame: frame, barHeight: layout.barHeight),
                            onActivate: { model.activate(item.id, store: store) },
                            onContextMenu: { model.openContextMenu(for: item.id, store: store) },
                            onDragChange: { model.dragChanged(id: item.appID, translationX: $0, pointerX: $1) },
                            onDragEnd: { withAnimation(reorderAnimation) { model.dragEnded(store: store) } })
                            .offset(x: frame.minX, y: frame.minY - (isDragged ? TaskbarMetrics.dragLift : 0))
                            .zIndex(isDragged ? 1 : 0)
                            .onDisappear { model.dragCancelled(id: item.appID) }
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
                    frame: layout.trashFrame, sizeClass: layout.sizeClass,
                    onHoverChange: tooltipHover(owner: ScreenModel.trashOwner, frame: layout.trashFrame, barHeight: layout.barHeight) {
                        store.trash.retryIfDenied()
                        return store.trash.tooltip
                    },
                    onActivate: { model.activate(ScreenModel.trashOwner, store: store) },
                    onContextMenu: { model.openContextMenu(for: ScreenModel.trashOwner, store: store) })
                    .offset(x: layout.trashFrame.minX, y: layout.trashFrame.minY)
                ShowDesktopButtonView(
                    frame: layout.showDesktopFrame,
                    onHoverChange: tooltipHover(
                        owner: ScreenModel.showDesktopOwner, frame: layout.showDesktopFrame, barHeight: layout.barHeight
                    ) { "바탕 화면 보기" },
                    onActivate: { model.activate(ScreenModel.showDesktopOwner, store: store) })
                    .offset(x: layout.showDesktopFrame.minX, y: layout.showDesktopFrame.minY)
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
            flyoutHover = hover(owner: item.appID, buttonID: item.id, frame: frame, barHeight: barHeight, kind: .preview, delay: delay) { screen in
                WindowsFlyout.makeContent(for: item, store: store, screen: screen)
            }
        } else {
            flyoutHover = tooltipHover(owner: item.id, frame: frame, barHeight: barHeight) { item.name }
        }
        let keyOwner = "button:\(item.id)"
        return { isInside in
            flyoutHover(isInside)
            if isInside, item.isRunning, model.drag == nil, let anchor = placement(frame: frame, barHeight: barHeight)?.anchor {
                HoverKeyTap.shared.enter(.init(owner: keyOwner, kind: .appButton, rect: anchor, itemID: item.id, appID: item.appID, displayID: model.displayID) { [store] action in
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

    /// 버튼 위에 포인터가 올라오거나 떠날 때 플라이아웃 열기·닫기를 알리는 함수를 만듭니다. `buttonID`가 없으면 `owner`가 버튼 하나뿐입니다.
    private func hover(
        owner: String, buttonID: String? = nil, frame: CGRect, barHeight: CGFloat, kind: FlyoutKind,
        delay: TimeInterval = DesignTokens.Motion.hoverDelay,
        content: @escaping @MainActor (NSScreen) -> NSView
    ) -> (Bool) -> Void {
        return { isInside in
            guard model.drag == nil else { return }
            guard isInside else {
                FlyoutController.shared.hoverEnded(owner: owner, buttonID: buttonID)
                return
            }
            guard let place = placement(frame: frame, barHeight: barHeight) else { return }
            FlyoutController.shared.hoverBegan(
                owner: owner, buttonID: buttonID, anchor: place.anchor, barTop: place.barTop, on: place.screen, kind: kind,
                delay: delay
            ) { content(place.screen) }
        }
    }

    private func placement(frame: CGRect, barHeight: CGFloat) -> (screen: NSScreen, anchor: CGRect, barTop: CGFloat)? {
        model.placement(frame: frame, barHeight: barHeight)
    }

    private var background: some View {
        ZStack(alignment: .top) {
            if Theme.prefersSolidSurfaces {
                Theme.swiftUIColor(store.settings.settings.taskbarColor(DesignTokens.taskbarBgSolid))
            } else {
                let tint = store.settings.settings.taskbarColor(DesignTokens.taskbarBg)
                AcrylicBackground(tint: tint, recipe: .base)
                    .id("\(tint.light.hex)\(tint.dark.hex)")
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
