import AppKit
import Observation
import SwiftUI
import TaskbarCore

/// 창 미리보기와 창 목록 플라이아웃이 함께 쓰는 상태입니다. 열려 있는 동안 1초마다 창 목록과 썸네일을 새로 읽습니다.
@MainActor @Observable
final class WindowsFlyoutModel {
    let appName: String
    let icon: NSImage
    private(set) var windows: [WindowInfo]
    private(set) var thumbnails: [String: CGImage] = [:]
    /// 키보드로 고른 창의 위치입니다. 키보드를 쓰기 전에는 nil입니다.
    var selection: Int?

    @ObservationIgnored private let source: @MainActor () -> [WindowInfo]
    /// nil이면 썸네일을 캡처하지 않습니다.
    @ObservationIgnored private let maxPixelSize: CGSize?
    @ObservationIgnored private let provider = ThumbnailProvider()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored weak var host: NSView?

    init(appName: String, icon: NSImage, source: @escaping @MainActor () -> [WindowInfo], maxPixelSize: CGSize?, keyboard: Bool) {
        self.appName = appName
        self.icon = icon
        self.source = source
        self.maxPixelSize = maxPixelSize
        windows = source()
        if keyboard { selection = windows.firstIndex(where: \.isFocused) ?? 0 }
    }

    /// 새로 읽기를 시작합니다. 플라이아웃 패널이 보이지 않게 되면 스스로 멈춥니다.
    func start() {
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let keepGoing = await self?.tick(), keepGoing else { return }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func tick() async -> Bool {
        defer { ticks += 1 }
        if ticks > 0, host?.window?.isVisible != true { return false }
        let latest = source()
        if latest.count != windows.count {
            FlyoutController.shared.close()
            return false
        }
        windows = latest
        guard let maxPixelSize else { return true }
        var images = thumbnails.filter { entry in latest.contains { $0.id == entry.key && !$0.isMinimized } }
        for (pid, group) in Dictionary(grouping: latest, by: \.pid) {
            let summaries = group.map {
                WindowSummary(id: $0.id, title: $0.title, isMinimized: $0.isMinimized, isFocused: $0.isFocused, frame: $0.frame)
            }
            let result = await provider.thumbnails(for: summaries, pid: pid, maxSize: maxPixelSize)
            images.merge(result) { _, new in new }
        }
        thumbnails = images
        return true
    }

    func moveSelection(by delta: Int) {
        guard !windows.isEmpty else { return }
        guard let selection else {
            self.selection = delta > 0 ? 0 : windows.count - 1
            return
        }
        self.selection = (selection + delta + windows.count) % windows.count
    }

    func activateSelected() {
        guard let selection, windows.indices.contains(selection) else { return }
        activate(windows[selection])
    }

    /// 창을 앞으로 가져오고(최소화돼 있으면 복원) 플라이아웃을 닫습니다.
    func activate(_ window: WindowInfo) {
        window.isMinimized ? AppActions.restore(window) : AppActions.raise(window)
        FlyoutController.shared.close()
    }

    /// 창의 닫기 버튼을 누릅니다.
    func close(_ window: WindowInfo) {
        Task.detached {
            try? window.element.element(kAXCloseButtonAttribute)?.perform(kAXPressAction)
        }
    }

    func accessibilityTitle(of window: WindowInfo) -> String {
        window.isMinimized ? "\(window.title), 최소화됨" : window.title
    }
}

/// 첫 클릭이 창 활성화에 쓰이지 않고 바로 컨트롤에 전달되는 호스팅 뷰입니다.
private final class FlyoutHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 앱 버튼의 창 플라이아웃 내용을 만듭니다. 화면 기록 권한이 있으면 썸네일, 없으면 창 제목 목록입니다.
@MainActor
enum WindowsFlyout {
    static func makeContent(for item: TaskbarItem, store: TaskbarStore, screen: NSScreen, keyboard: Bool) -> NSView {
        let granted = ScreenRecordingPermission.isGranted
        let thumbSize = thumbSize(count: item.windows.count, on: screen)
        let scale = screen.backingScaleFactor
        let model = WindowsFlyoutModel(
            appName: item.name, icon: store.icon(for: item),
            source: { store.windowInfos(for: item, on: screen) },
            maxPixelSize: granted ? CGSize(width: thumbSize.width * scale, height: thumbSize.height * scale) : nil,
            keyboard: keyboard)
        let view: NSView
        if granted {
            view = FlyoutHostingView(rootView: ThumbnailFlyoutView(model: model, thumbSize: thumbSize))
        } else {
            let showsHint = !store.settings.settings.hideScreenRecordingHint
            view = FlyoutHostingView(rootView: WindowListFlyoutView(model: model, showsHint: showsHint))
        }
        model.host = view
        model.start()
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
