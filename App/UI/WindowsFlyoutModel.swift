import AppKit
import Observation
import OSLog
import SwiftUI
import TaskbarCore

private let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "windows-flyout")

/// 키보드로 고른 항목입니다.
enum FlyoutSelection: Equatable {
    case window(String)
}

/// 창 미리보기와 창 목록 플라이아웃이 함께 쓰는 상태입니다. 열려 있는 동안 1초마다 창 목록과 썸네일을 새로 읽습니다.
@MainActor @Observable
final class WindowsFlyoutModel {
    let appName: String
    let icon: NSImage
    private(set) var windows: [WindowInfo]
    private(set) var thumbnails: [String: CGImage] = [:]
    private(set) var thumbSize: CGSize
    /// 키보드로 고른 항목입니다. 키보드를 쓰기 전에는 nil입니다.
    var selection: FlyoutSelection?

    @ObservationIgnored private let owner: String
    @ObservationIgnored private let screen: NSScreen
    @ObservationIgnored private let source: @MainActor () -> [WindowInfo]
    @ObservationIgnored private let capturesThumbnails: Bool
    @ObservationIgnored private let provider = ThumbnailProvider()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored weak var host: NSView?

    init(
        appName: String, icon: NSImage, owner: String, screen: NSScreen, source: @escaping @MainActor () -> [WindowInfo],
        capturesThumbnails: Bool, keyboard: Bool
    ) {
        self.appName = appName
        self.icon = icon
        self.owner = owner
        self.screen = screen
        self.source = source
        self.capturesThumbnails = capturesThumbnails
        let initial = source()
        windows = initial
        thumbSize = WindowsFlyout.thumbSize(count: initial.count, on: screen)
        if keyboard { selection = initial.first(where: \.isFocused).map { .window($0.id) } ?? initial.first.map { .window($0.id) } }
    }

    /// 새로 읽기를 시작합니다. 패널이 보이지 않게 되거나 `stop()`을 부르면 멈춥니다.
    func start() {
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let keepGoing = await self?.tick(), keepGoing else { return }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stop() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    private func tick() async -> Bool {
        defer { ticks += 1 }
        if ticks > 0, host?.window?.isVisible != true { return false }
        let latest = source()
        if latest.isEmpty {
            FlyoutController.shared.close(owner: owner)
            return false
        }
        if latest.map(\.id) != windows.map(\.id) { await applyWindowSetChange(latest) }
        windows = latest
        guard capturesThumbnails else { return true }
        var images = thumbnails.filter { entry in latest.contains { $0.id == entry.key && !$0.isMinimized } }
        let scale = screen.backingScaleFactor
        let maxPixelSize = CGSize(width: thumbSize.width * scale, height: thumbSize.height * scale)
        for (pid, group) in Dictionary(grouping: latest, by: \.pid) {
            let summaries = group.map {
                WindowSummary(id: $0.id, title: $0.title, isMinimized: $0.isMinimized, isFocused: $0.isFocused, frame: $0.frame)
            }
            let result = await provider.thumbnails(for: summaries, pid: pid, maxSize: maxPixelSize)
            images.merge(result) { _, new in new }
        }
        guard !Task.isCancelled else { return false }
        thumbnails = images
        return true
    }

    /// 창이 늘거나 줄었을 때 카드 목록을 바꾸고 패널을 새 크기에 맞춥니다. 고른 창이 사라지면 같은 위치의 창을 고릅니다.
    private func applyWindowSetChange(_ latest: [WindowInfo]) async {
        if case .window(let id) = selection, !latest.contains(where: { $0.id == id }) {
            let index = windows.firstIndex { $0.id == id } ?? 0
            selection = .window(latest[min(index, latest.count - 1)].id)
        }
        windows = latest
        thumbSize = WindowsFlyout.thumbSize(count: latest.count, on: screen)
        try? await Task.sleep(for: .milliseconds(50))
        FlyoutController.shared.refit(owner: owner)
    }

    private var selectableItems: [FlyoutSelection] {
        windows.map { .window($0.id) }
    }

    func moveSelection(by delta: Int) {
        let items = selectableItems
        guard !items.isEmpty else { return }
        guard let selection, let index = items.firstIndex(of: selection) else {
            self.selection = delta > 0 ? items.first : items.last
            return
        }
        self.selection = items[(index + delta + items.count) % items.count]
    }

    func isSelected(_ window: WindowInfo) -> Bool { selection == .window(window.id) }

    func activateSelected() {
        switch selection {
        case .window(let id): windows.first { $0.id == id }.map(activate)
        case nil: break
        }
    }

    func closeSelected() {
        guard case .window(let id) = selection, let window = windows.first(where: { $0.id == id }) else { return }
        close(window)
    }

    /// 창을 앞으로 가져오고(최소화돼 있으면 복원) 플라이아웃을 닫습니다.
    func activate(_ window: WindowInfo) {
        window.isMinimized ? AppActions.restore(window) : AppActions.raise(window)
        FlyoutController.shared.close(owner: owner)
    }

    /// 창의 닫기 버튼을 누릅니다.
    func close(_ window: WindowInfo) {
        Task.detached {
            guard let button = window.element.element(kAXCloseButtonAttribute) else {
                logger.error("close: no close button for \(window.title, privacy: .private)")
                return
            }
            do {
                try button.perform(kAXPressAction)
            } catch {
                logger.error("close failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// 포인터가 `window`의 카드나 행 위에 올라오거나 벗어났을 때 부릅니다. 올라와 있는 동안 W는 그 창을 닫고 Q는 앱을 종료합니다.
    func hoverChanged(_ isInside: Bool, window: WindowInfo) {
        let keyOwner = "window:\(window.id)"
        guard isInside else {
            HoverKeyTap.shared.leave(owner: keyOwner)
            return
        }
        guard let rect = FlyoutController.shared.finalFrame(owner: owner) else { return }
        let pids = Set(windows.map(\.pid))
        HoverKeyTap.shared.enter(.init(owner: keyOwner, kind: .previewWindow, rect: rect) { [weak self] action in
            switch action {
            case .closeWindow: self?.close(window)
            case .quitApp: pids.forEach { AppActions.quit(pid: $0, force: false) }
            }
        })
    }

    func accessibilityTitle(of window: WindowInfo) -> String {
        var parts = [window.title]
        if window.isFocused { parts.append("맨 앞 창") }
        if window.isMinimized { parts.append("최소화됨") }
        return parts.joined(separator: ", ")
    }
}

/// 첫 클릭이 창 활성화에 쓰이지 않고 바로 컨트롤에 전달되며, 플라이아웃이 닫힐 때 알림을 받는 호스팅 뷰입니다.
final class FlyoutHostingView<Content: View>: NSHostingView<Content>, FlyoutDismissible {
    var onDismiss: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func flyoutDidDismiss() { onDismiss?() }
}

/// 앱 버튼의 창 플라이아웃 내용을 만듭니다. 화면 기록 권한이 있으면 썸네일, 없으면 창 제목 목록입니다.
@MainActor
enum WindowsFlyout {
    static func makeContent(for item: TaskbarItem, store: TaskbarStore, screen: NSScreen, keyboard: Bool) -> NSView {
        let granted = ScreenRecordingPermission.isGranted
        let model = WindowsFlyoutModel(
            appName: item.name, icon: store.icon(for: item), owner: item.id, screen: screen,
            source: { store.windowInfos(for: item, on: screen) },
            capturesThumbnails: granted, keyboard: keyboard)
        let view: NSView
        if granted {
            view = host(ThumbnailFlyoutView(model: model), model: model)
        } else {
            view = host(WindowListFlyoutView(model: model), model: model)
        }
        model.host = view
        model.start()
        return view
    }

    private static func host<Content: View>(_ root: Content, model: WindowsFlyoutModel) -> NSView {
        let view = FlyoutHostingView(rootView: root)
        view.onDismiss = { [weak model] in model?.stop() }
        return view
    }

    /// 카드가 화면 너비를 넘으면 썸네일 상자를 비율을 지켜 줄입니다.
    static func thumbSize(count: Int, on screen: NSScreen) -> CGSize {
        let padding = DesignTokens.space4
        let available = screen.frame.width - 2 * FlyoutPlacement.defaultMargin
        let n = CGFloat(max(count, 1))
        let fitted = (available - 2 * padding - (n - 1) * DesignTokens.space8) / n - 2 * padding
        let width = max(min(DesignTokens.thumbWidth, fitted), 64)
        return CGSize(width: width, height: width * DesignTokens.thumbHeight / DesignTokens.thumbWidth)
    }
}
