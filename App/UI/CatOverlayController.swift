import AppKit
import Observation
import SwiftUI
import TaskbarCore

/// 주 화면 작업표시줄 위에 고양이 패널을 띄웁니다. 설정이 꺼져 있으면 패널과 시뮬레이션을 두지 않습니다.
@MainActor
final class CatOverlayController {
    /// 막대 위로 고양이가 점프할 수 있게 패널을 더 높이는 값입니다.
    private static let headroom: CGFloat = 32
    private static let floorY: CGFloat = 2

    private let store: TaskbarStore
    private var model: ScreenModel?
    private var screen: NSScreen?
    private var panel: NSPanel?
    private var box: CatSimBox?
    /// 마지막으로 건 관찰의 번호입니다. 이전 관찰이 알려 온 변경은 무시합니다.
    private var trackingGeneration = 0

    init(store: TaskbarStore) {
        self.store = store
        store.onItemClick = { [weak self] id in self?.box?.sim.noteIconClick(id) }
    }

    /// 고양이를 놓을 화면과 그 화면의 막대 모델을 정합니다. 화면 구성이 바뀔 때마다 다시 부릅니다.
    func attach(model: ScreenModel, screen: NSScreen) {
        self.model = model
        self.screen = screen
        track()
    }

    /// 설정과 막대 레이아웃이 바뀌면 `update()`를 다시 부릅니다.
    private func track() {
        trackingGeneration += 1
        let generation = trackingGeneration
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.trackingGeneration else { return }
                self.track()
            }
        }
    }

    private func update() {
        let settings = store.settings.settings
        guard settings.catsEnabled, let screen, let layout = model?.layout else { return teardown() }
        let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                           height: layout.barHeight + Self.headroom)
        if let box {
            if box.sim.cats.count != settings.catCount { box.sim.setCount(settings.catCount) }
        } else if let world = makeWorld() {
            box = CatSimBox(sim: CatSim(count: settings.catCount, world: world, rng: SystemRandomNumberGenerator()))
        }
        guard let box else { return }
        let panel = panel ?? makePanel(box: box, frame: frame)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        self.panel = panel
    }

    private func teardown() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel?.close()
        panel = nil
        box = nil
    }

    private func makePanel(box: CatSimBox, frame: NSRect) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: CatOverlayView(box: box) { [weak self] in self?.makeWorld() })
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.orderFrontRegardless()
        return panel
    }

    /// 막대 레이아웃(위가 y=0)을 패널 좌표(아래가 y=0)의 세계로 바꿉니다.
    /// 아이콘 사각형은 버튼 가운데의 아이콘 크기 정사각형이고, 잘린 버튼은 뺍니다.
    private func makeWorld() -> CatWorld? {
        guard let model, let screen, let layout = model.layout else { return nil }
        let side = layout.sizeClass == .compact ? DesignTokens.iconSizeCompact : DesignTokens.iconSize
        func iconRect(_ frame: CGRect) -> CGRect {
            CGRect(x: frame.midX - side / 2, y: layout.barHeight - frame.midY - side / 2, width: side, height: side)
        }
        var tops: [String: CGRect] = [:]
        for (index, item) in model.items.enumerated()
        where layout.buttonFrames.indices.contains(index) && !layout.isButtonClipped(at: index) {
            tops[item.id] = iconRect(layout.buttonFrames[index])
        }
        return CatWorld(
            barWidth: screen.frame.width, floorY: Self.floorY, iconTops: tops,
            trash: layout.trashFrame.isEmpty ? nil : iconRect(layout.trashFrame),
            trashEmpty: store.trash.status == .empty, reduceMotion: Theme.reduceMotion)
    }
}
