import AppKit
import Observation
import OSLog
import SwiftUI
import TaskbarCore

private final class TaskbarHostingView: NSHostingView<TaskbarView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 모니터마다 화면 아래쪽에 작업표시줄 패널을 하나씩 만들고, 화면 구성이 바뀌면 따라갑니다.
@MainActor
final class TaskbarPanelController {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "panels")

    private let store: TaskbarStore
    private var models: [CGDirectDisplayID: ScreenModel] = [:]
    /// 화면별 직전 크기 등급입니다. 관찰 대상이 아니므로 `refresh()`가 스스로를 다시 부르지 않습니다.
    private var sizeClasses: [CGDirectDisplayID: SizeClass] = [:]
    /// 화면별 직전 단추 합침 결정입니다. `sizeClasses`처럼 관찰 대상이 아닙니다.
    private var combinedScreens: [CGDirectDisplayID: Bool] = [:]
    /// 화면별 직전 레이블 숨김 결정입니다. 합친 단추에서만 뜻이 있습니다.
    private var labelsHiddenScreens: [CGDirectDisplayID: Bool] = [:]
    private var reservations: [CGDirectDisplayID: CGFloat] = [:]
    private var screenObserver: (any NSObjectProtocol)?

    private(set) var panels: [CGDirectDisplayID: NSPanel] = [:]
    /// 화면별 막대 높이가 바뀔 때마다 부릅니다.
    var onReservationChange: (([CGDirectDisplayID: CGFloat]) -> Void)?
    /// 화면 구성을 맞출 때마다 연결된 화면(주 화면이 먼저)과 각 화면의 모델로 부릅니다.
    var onScreens: (([(model: ScreenModel, screen: NSScreen)]) -> Void)?

    init(store: TaskbarStore) {
        self.store = store
    }

    func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncPanels()
                self?.refresh()
            }
        }
        syncPanels()
        track()
    }

    /// 화면 목록에 맞춰 패널을 만들고 지웁니다.
    private func syncPanels() {
        let screens = Dictionary(NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } },
                                 uniquingKeysWith: { first, _ in first })
        let removed = panels.keys.filter { screens[$0] == nil }
        for id in removed {
            panels[id]?.orderOut(nil)
            panels[id]?.contentView = nil
            panels[id]?.close()
            panels[id] = nil
            sizeClasses[id] = nil
            combinedScreens[id] = nil
            labelsHiddenScreens[id] = nil
            models[id] = nil
            reservations[id] = nil
        }
        var created = 0
        for (id, screen) in screens where panels[id] == nil {
            let model = ScreenModel(displayID: id)
            models[id] = model
            panels[id] = makePanel(for: screen, model: model)
            created += 1
        }
        onScreens?(NSScreen.screens.compactMap { screen in
            screen.displayID.flatMap { models[$0] }.map { (model: $0, screen: screen) }
        })
        Self.logger.info("panels synced: created \(created), removed \(removed.count), total \(self.panels.count)")
    }

    private func makePanel(for screen: NSScreen, model: ScreenModel) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                                height: DesignTokens.taskbarHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        // 독보다 한 층 위여서 Mission Control에서 나타나는 독을 가립니다.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let hosting = TaskbarHostingView(rootView: TaskbarView(store: store, model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.orderFrontRegardless()
        return panel
    }

    /// `refresh()`가 읽은 관찰 값이 바뀌면 다시 계산합니다.
    private func track() {
        withObservationTracking {
            refresh()
        } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
    }

    private func refresh() {
        var heights: [CGDirectDisplayID: CGFloat] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayID, let panel = panels[id], let model = models[id] else { continue }
            let combinedItems = store.items(for: screen)
            let splitItems = TaskbarItems.splitByWindow(combinedItems, windowOrder: store.windowOrder)
            let previousClass = sizeClasses[id] ?? .regular
            let mode = store.settings.settings.combineButtons
            let available = TaskbarLayout.availableWidth(barWidth: screen.frame.width, sizeClass: previousClass)
            let margin = previousClass == .compact ? DesignTokens.buttonMinWidthCompact : DesignTokens.buttonMinWidth
            func fullWidth(_ items: [TaskbarItem]) -> CGFloat {
                TaskbarLayout.fullWidth(
                    labelWidths: items.map(labelWidth), pinnedCount: items.filter(\.isPinned).count,
                    showLabels: true, sizeClass: previousClass)
            }
            let isCombined = CombineDecision.shouldCombine(
                mode: mode, splitWidth: fullWidth(splitItems), available: available,
                previouslyCombined: combinedScreens[id] ?? false, margin: margin)
            combinedScreens[id] = isCombined
            // 합친 목록이 레이블을 단 채로 다 들어가면 레이블을 남기고, 아니면 숨깁니다. 항상은 늘 숨깁니다.
            let hidesLabels = isCombined && (mode == .always || CombineDecision.shouldCombine(
                mode: .whenFull, splitWidth: fullWidth(combinedItems), available: available,
                previouslyCombined: labelsHiddenScreens[id] ?? false, margin: margin))
            labelsHiddenScreens[id] = hidesLabels
            let items = isCombined ? combinedItems : splitItems
            let result = TaskbarLayout.layout(LayoutInput(
                barWidth: screen.frame.width,
                labelWidths: items.map(labelWidth),
                settings: store.settings.settings,
                previousSizeClass: previousClass,
                pinnedCount: items.filter(\.isPinned).count,
                showLabels: !hidesLabels))
            sizeClasses[id] = result.sizeClass
            model.apply(items: items, layout: result, runningIDs: store.runningItemIDs)
            let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                               height: result.barHeight)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            heights[id] = result.barHeight
        }
        if heights != reservations {
            reservations = heights
            onReservationChange?(heights)
        }
    }

    /// 실행 중이 아닌 버튼은 레이블을 그리지 않으므로 nil입니다.
    private func labelWidth(for item: TaskbarItem) -> CGFloat? {
        guard item.isRunning else { return nil }
        return ceil((item.label as NSString).size(withAttributes: [.font: TaskbarMetrics.captionFont]).width)
    }
}
