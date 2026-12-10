import AppKit
import Observation
import OSLog
import SwiftUI
import TaskbarCore

private let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "windows-flyout")

/// 창 미리보기와 창 목록 플라이아웃이 함께 쓰는 상태입니다. 보이기 전에 첫 썸네일을 읽고, 열려 있는 동안 1초마다 창 목록과 썸네일을 새로 읽습니다.
@MainActor @Observable
final class WindowsFlyoutModel {
    let appName: String
    let icon: NSImage
    private(set) var windows: [WindowInfo]
    private(set) var thumbnails: [String: CGImage] = [:]
    private(set) var thumbSize: CGSize

    @ObservationIgnored private let owner: String
    @ObservationIgnored private let screen: NSScreen
    @ObservationIgnored private let source: @MainActor () -> [WindowInfo]
    @ObservationIgnored private let capturesThumbnails: Bool
    @ObservationIgnored private let provider = ThumbnailProvider()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private var firstLoad: Task<Void, Never>?
    /// 첫 창 목록·썸네일 읽기가 끝났으면 true입니다.
    @ObservationIgnored private(set) var isLoaded = false
    /// 닫기를 눌러 카드에서 먼저 뺀 창입니다. 창 목록에서 실제로 사라지면 지우고,
    /// 저장 확인 등으로 `closingGrace` 안에 닫히지 않으면 카드를 되살립니다.
    @ObservationIgnored private var closing: Set<String> = []
    private static let closingGrace = Duration.seconds(2)
    @ObservationIgnored weak var host: NSView?

    init(
        appName: String, icon: NSImage, owner: String, screen: NSScreen, source: @escaping @MainActor () -> [WindowInfo],
        capturesThumbnails: Bool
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
    }

    /// 첫 창 목록·썸네일 읽기를 시작하고 그 작업을 돌려줍니다. 이미 시작했으면 같은 작업을 돌려줍니다.
    func beginLoading() -> Task<Void, Never> {
        if let firstLoad { return firstLoad }
        let task = Task { [weak self] in
            _ = await self?.tick()
            self?.isLoaded = true
        }
        firstLoad = task
        return task
    }

    /// 첫 읽기가 끝난 뒤 1초마다 새로 읽습니다. 패널이 보이지 않게 되거나 `stop()`을 부르면 멈춥니다.
    func start() {
        guard refreshTask == nil else { return }
        let first = beginLoading()
        refreshTask = Task { [weak self] in
            await first.value
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let keepGoing = await self?.tick(), keepGoing else { return }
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
        let read = source()
        closing.formIntersection(read.map(\.id))
        let latest = read.filter { !closing.contains($0.id) }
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
                WindowSummary(
                    id: $0.id, title: $0.title, isMinimized: $0.isMinimized, isFocused: $0.isFocused,
                    frame: $0.frame, windowNumber: $0.windowNumber)
            }
            let result = await provider.thumbnails(for: summaries, pid: pid, maxSize: maxPixelSize)
            images.merge(result) { _, new in new }
        }
        guard !Task.isCancelled else { return false }
        thumbnails = images
        return true
    }

    /// 창이 늘거나 줄었을 때 카드 목록을 바꾸고 패널을 새 크기에 맞춥니다.
    private func applyWindowSetChange(_ latest: [WindowInfo]) async {
        windows = latest
        thumbSize = WindowsFlyout.thumbSize(count: latest.count, on: screen)
        try? await Task.sleep(for: .milliseconds(50))
        FlyoutController.shared.refit(owner: owner)
    }

    /// 창을 앞으로 가져오고(최소화돼 있으면 복원) 플라이아웃을 닫습니다.
    func activate(_ window: WindowInfo) {
        window.isMinimized ? AppActions.restore(window) : AppActions.raise(window)
        FlyoutController.shared.close(owner: owner)
    }

    /// 창의 닫기 버튼을 누릅니다.
    /// 카드는 바로 빼고, 남은 창이 없으면 플라이아웃을 닫습니다.
    func close(_ window: WindowInfo) {
        closing.insert(window.id)
        HoverKeyTap.shared.leave(owner: "window:\(window.id)")
        Task { [weak self] in
            try? await Task.sleep(for: Self.closingGrace)
            self?.closing.remove(window.id)
        }
        let remaining = windows.filter { $0.id != window.id }
        if remaining.isEmpty {
            FlyoutController.shared.close(owner: owner)
        } else {
            thumbnails[window.id] = nil
            Task { await applyWindowSetChange(remaining) }
        }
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
            case .quitApp:
                pids.forEach { AppActions.quit(pid: $0, force: false) }
                if let owner = self?.owner { FlyoutController.shared.close(owner: owner) }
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

/// 첫 클릭이 창 활성화에 쓰이지 않고 바로 컨트롤에 전달되며, 플라이아웃이 보이기 전에 내용을 채우고, 닫힐 때 알림을 받는 호스팅 뷰입니다.
final class FlyoutHostingView<Content: View>: NSHostingView<Content>, FlyoutDismissible, FlyoutPreparing {
    var onDismiss: (() -> Void)?
    /// 패널에 붙을 때 부릅니다.
    var onAttach: (() -> Void)?
    var onPrepare: (() -> Task<Void, Never>)?
    var preparedCheck: () -> Bool = { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onAttach?() }
    }

    func flyoutDidDismiss() { onDismiss?() }

    func beginPreparing() -> Task<Void, Never>? { onPrepare?() }

    var isPrepared: Bool { preparedCheck() }
}

/// 앱 버튼의 창 플라이아웃 내용을 만듭니다. 화면 기록 권한이 있으면 썸네일, 없으면 창 제목 목록입니다.
@MainActor
enum WindowsFlyout {
    static func makeContent(for item: TaskbarItem, store: TaskbarStore, screen: NSScreen) -> NSView {
        let granted = ScreenRecordingPermission.isGranted
        let model = WindowsFlyoutModel(
            appName: item.name, icon: store.icon(for: item), owner: item.id, screen: screen,
            source: { store.windowInfos(for: item, on: screen) },
            capturesThumbnails: granted)
        let view: NSView
        if granted {
            view = host(ThumbnailFlyoutView(model: model), model: model)
        } else {
            view = host(WindowListFlyoutView(model: model), model: model)
        }
        model.host = view
        return view
    }

    private static func host<Content: View>(_ root: Content, model: WindowsFlyoutModel) -> NSView {
        let view = FlyoutHostingView(rootView: root)
        view.onDismiss = { [weak model] in model?.stop() }
        view.onAttach = { [weak model] in model?.start() }
        view.onPrepare = { [weak model] in model?.beginLoading() ?? Task {} }
        view.preparedCheck = { [weak model] in model?.isLoaded ?? true }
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
