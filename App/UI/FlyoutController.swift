import AppKit
import Observation
import TaskbarCore

enum FlyoutKind {
    case tooltip, preview, menu
}

/// 플라이아웃이 닫힐 때 알림을 받아야 하는 내용 뷰입니다.
@MainActor
protocol FlyoutDismissible: AnyObject {
    func flyoutDidDismiss()
}

/// 작업표시줄 위에 뜨는 플라이아웃(이름표, 미리보기, 우클릭 메뉴)을 한 번에 하나만 엽니다.
/// 우클릭 메뉴의 하위 메뉴만 부모 메뉴 옆에 자식 패널로 함께 열립니다.
/// 좌표는 모두 AppKit 화면 좌표입니다. `barTop`은 그 화면 작업표시줄 패널의 윗면 y입니다.
@MainActor @Observable
final class FlyoutController {
    static let shared = FlyoutController()

    private struct Presented {
        let panel: TransientPanel
        let chrome: FlyoutChrome
        let content: NSView
        let owner: String
        /// 플라이아웃이 기대고 있는 버튼의 id입니다. 같은 앱의 다른 창 단추로 옮기면 바뀝니다.
        var buttonID: String
        let kind: FlyoutKind
        var anchor: CGRect
        let barTop: CGFloat
        let screen: NSScreen
        /// 카드(그림자 여백을 뺀 본체)가 놓이는 화면 프레임입니다.
        var cardFrame: CGRect
        /// 하위 메뉴 패널이 닫힐 때 부르는 함수입니다. 인자는 닫힐 때 그 패널이 키 창이었는지입니다.
        var onClosed: ((Bool) -> Void)?
    }

    private var presented: Presented?
    /// 우클릭 메뉴의 하위 메뉴 패널입니다. 부모 메뉴가 열려 있는 동안에만 있으며 한 번에 하나입니다.
    private var child: Presented?
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var hover = HoverSequence()
    /// 포인터가 지금 올라가 있는 버튼의 id입니다. 같은 앱의 단추 사이를 옮길 때 나중 단추의 들어옴이 앞 단추의 벗어남보다 먼저 와도 닫히지 않게 합니다.
    private var hoveredButton: String?
    @ObservationIgnored private var localKeyMonitor: Any?
    @ObservationIgnored private var globalKeyMonitor: Any?
    @ObservationIgnored private var localClickMonitor: Any?
    @ObservationIgnored private var globalClickMonitor: Any?
    @ObservationIgnored private var activationObserver: (any NSObjectProtocol)?

    /// 미리보기가 닫히기까지 기다리는 시간(초)을 돌려주는 함수입니다. 설정값을 읽는 쪽이 채웁니다.
    var previewCloseDelay: () -> TimeInterval = { DesignTokens.Motion.closeDelay }

    private init() {}

    func isOpen(owner: String) -> Bool { presented?.owner == owner }

    /// 우클릭 메뉴가 열려 있으면 그 메뉴를 연 버튼의 owner입니다. 버튼은 이 값으로 호버 모양을 유지합니다.
    var menuOwner: String? { presented?.kind == .menu ? presented?.owner : nil }

    /// owner 앱의 창 미리보기가 `displayID` 화면에서 `buttonID` 버튼에 기대어 열려 있으면 true입니다. 버튼은 이 값으로 호버 모양을 유지합니다.
    func isPreviewOpen(owner: String, buttonID: String, on displayID: CGDirectDisplayID) -> Bool {
        presented?.kind == .preview && presented?.owner == owner && presented?.buttonID == buttonID
            && presented?.screen.displayID == displayID
    }

    /// `content`를 `anchor` 위에 엽니다. 이미 열려 있는 플라이아웃은 먼저 닫습니다.
    /// 메뉴만 키 창이 되며(방향키·Enter·Esc), 나머지는 키 포커스를 가져가지 않습니다.
    /// `rises`가 false면 아래에서 올라오지 않고 제자리에서 나타납니다.
    func show(
        content: NSView, anchor: CGRect, barTop: CGFloat, on screen: NSScreen, kind: FlyoutKind, owner: String,
        buttonID: String? = nil, rises: Bool = true
    ) {
        cancelTimers()
        dismissImmediately()

        let keyable = kind == .menu
        let chrome = FlyoutChrome(content: content, kind: kind)
        let contentFrame = FlyoutPlacement.frame(
            size: chrome.cardSize, anchor: anchor, barTop: barTop, screenFrame: screen.frame)
        let frame = chrome.panelFrame(forCardFrame: contentFrame)

        let panel = TransientPanel(contentView: chrome, canBecomeKey: keyable)
        panel.appearance = Theme.appearance(for: kind)
        panel.onCancel = { [weak self] in self?.close() }
        chrome.onHover = { [weak self, weak panel] inside in
            guard let self, let panel, presented?.panel === panel else { return }
            flyoutHoverChanged(inside)
        }
        presented = Presented(
            panel: panel, chrome: chrome, content: content, owner: owner, buttonID: buttonID ?? owner, kind: kind,
            anchor: anchor, barTop: barTop, screen: screen, cardFrame: contentFrame)
        installKeyMonitors()

        let rise = Theme.reduceMotion || !rises ? 0 : DesignTokens.space8
        panel.setFrame(frame.offsetBy(dx: 0, dy: -rise), display: false)
        panel.setAlpha(0, animated: false)
        if keyable { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.reduceMotion ? DesignTokens.Motion.fast : DesignTokens.Motion.normal
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0, 1)
            panel.setAlpha(1, animated: true)
            panel.animator().setFrame(frame, display: true)
        }
    }

    /// owner의 플라이아웃이 열려 있을 때만 닫습니다.
    func close(owner: String) {
        if isOpen(owner: owner) { close() }
    }

    /// owner의 플라이아웃 패널이 애니메이션을 마친 뒤 놓일 프레임입니다.
    func finalFrame(owner: String) -> CGRect? {
        guard let current = presented, current.owner == owner else { return nil }
        return current.chrome.panelFrame(forCardFrame: current.cardFrame)
    }

    /// owner의 플라이아웃 내용 크기가 바뀐 뒤 패널 크기와 자리를 새 크기에 맞춥니다.
    func refit(owner: String) {
        guard let current = presented, current.owner == owner else { return }
        current.chrome.refit()
        let cardFrame = FlyoutPlacement.frame(
            size: current.chrome.cardSize, anchor: current.anchor, barTop: current.barTop, screenFrame: current.screen.frame)
        presented?.cardFrame = cardFrame
        current.panel.setFrame(current.chrome.panelFrame(forCardFrame: cardFrame), display: true)
    }

    func close() {
        cancelTimers()
        dismissAnimated()
    }

    /// 열린 플라이아웃을 서서히 닫습니다. 예약된 열기는 그대로 둡니다.
    private func dismissAnimated() {
        guard let current = presented else { return }
        HoverKeyTap.shared.clear(kind: .previewWindow)
        dismissChild(returningKey: false, animated: true)
        presented = nil
        removeKeyMonitors()
        (current.content as? FlyoutDismissible)?.flyoutDidDismiss()
        fadeOut(current.panel)
    }

    private func fadeOut(_ panel: TransientPanel) {
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = DesignTokens.Motion.fast
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.setAlpha(0, animated: true)
        } completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        }
    }

    // MARK: 하위 메뉴

    /// 우클릭 메뉴(owner)의 하위 메뉴 패널을 부모 카드 오른쪽에 엽니다. 화면 오른쪽 끝을 넘으면 부모 왼쪽에 엽니다.
    /// 패널의 위 끝은 부모 카드 위 끝에서 `offsetFromCardTop`만큼 아래입니다. `takesKey`가 true면 패널이 키 창이 됩니다.
    func showSubmenu(
        content: NSView, owner: String, offsetFromCardTop: CGFloat, takesKey: Bool,
        onClosed: @escaping (Bool) -> Void
    ) {
        guard let parent = presented, parent.kind == .menu, parent.owner == owner else { return }
        dismissChild(returningKey: false, animated: false)

        let chrome = FlyoutChrome(content: content, kind: .menu)
        let cardFrame = FlyoutPlacement.submenuFrame(
            size: chrome.cardSize, parent: parent.cardFrame, rowTop: parent.cardFrame.maxY - offsetFromCardTop,
            barTop: parent.barTop, screenFrame: parent.screen.frame)
        let frame = chrome.panelFrame(forCardFrame: cardFrame)
        let panel = TransientPanel(contentView: chrome, canBecomeKey: true)
        panel.appearance = Theme.appearance(for: .menu)
        panel.onCancel = { [weak self] in self?.closeSubmenu() }
        child = Presented(
            panel: panel, chrome: chrome, content: content, owner: owner, buttonID: owner, kind: .menu,
            anchor: parent.anchor, barTop: parent.barTop, screen: parent.screen, cardFrame: cardFrame,
            onClosed: onClosed)

        panel.setFrame(frame, display: false)
        panel.setAlpha(0, animated: false)
        if takesKey { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = DesignTokens.Motion.fast
            panel.setAlpha(1, animated: true)
        }
    }

    /// 하위 메뉴 패널이 열려 있으면 그 패널에 키보드 포커스를 줍니다.
    func focusSubmenu() {
        child?.panel.makeKeyAndOrderFront(nil)
    }

    /// 하위 메뉴 패널만 닫습니다. 그 패널이 키 창이었으면 부모 메뉴가 키 창을 돌려받습니다.
    func closeSubmenu() {
        dismissChild(returningKey: true, animated: true)
    }

    private func dismissChild(returningKey: Bool, animated: Bool) {
        guard let current = child else { return }
        child = nil
        let wasKey = current.panel.isKeyWindow
        (current.content as? FlyoutDismissible)?.flyoutDidDismiss()
        if animated { fadeOut(current.panel) } else { current.panel.orderOut(nil) }
        let givesKeyBack = returningKey && wasKey
        if givesKeyBack { presented?.panel.makeKeyAndOrderFront(nil) }
        current.onClosed?(givesKeyBack)
    }

    /// 미리보기 내용이 덜 채워졌을 때 열기 지연 뒤에 더 기다리는 최대 시간입니다.
    private static let prepareTimeout = Duration.milliseconds(500)

    // MARK: 호버 규칙

    /// 포인터가 owner의 버튼 위에 올라왔을 때 부릅니다. `delay`초 뒤에 `makeContent()`로 만든 플라이아웃을 엽니다.
    /// 내용은 기다리기 시작할 때 만들어 미리 채웁니다. 지연이 끝나도 덜 채워졌으면 `prepareTimeout`까지 더 기다렸다가 엽니다.
    /// 같은 owner의 플라이아웃이 이미 열려 있으면 닫기 예약만 취소합니다. 다른 owner의 이름표는 바로 닫습니다.
    /// 다른 owner의 미리보기가 열려 있으면 그 미리보기를 닫힘 지연 동안 그대로 두었다가 새 플라이아웃으로 바로 바꿉니다.
    /// 미리보기로 가는 길에 이웃 버튼을 스쳐도 닫힘 지연 안에 미리보기에 닿으면 계속 열려 있습니다.
    /// 우클릭 메뉴가 열려 있으면 아무 일도 하지 않습니다. 메뉴는 Esc, 바깥 클릭, 항목 실행으로만 닫힙니다.
    func hoverBegan(
        owner: String, buttonID: String? = nil, anchor: CGRect, barTop: CGFloat, on screen: NSScreen,
        kind: FlyoutKind = .tooltip, delay: TimeInterval = DesignTokens.Motion.hoverDelay, makeContent: @escaping @MainActor () -> NSView
    ) {
        guard presented?.kind != .menu else { return }
        let buttonID = buttonID ?? owner
        hoveredButton = buttonID
        let open = presented?.owner
        let keepsOtherPreview = open != nil && open != owner && presented?.kind == .preview
        closeTask?.cancel()
        // 다른 owner의 이름표를 먼저 닫아(내용의 갱신 작업이 멈춤) 새 예약을 세웁니다. `close()`가 예약을 지우므로 닫은 뒤에 예약합니다.
        if let open, open != owner, !keepsOtherPreview { close() }
        if hover.enter(owner, open: open) == .keepOpen {
            openTask?.cancel()
            moveAnchor(to: anchor, buttonID: buttonID)
            return
        }
        let wait = keepsOtherPreview ? max(previewCloseDelay(), DesignTokens.Motion.fast) : delay
        openTask?.cancel()
        openTask = Task { [weak self] in
            let content = makeContent()
            let preparing = content as? FlyoutPreparing
            let loading = preparing?.beginPreparing()
            let deadline = ContinuousClock.now + .seconds(wait) + Self.prepareTimeout
            await withTaskCancellationHandler {
                try? await Task.sleep(for: .seconds(wait))
                // 지연이 0이어도 한 번 양보해, 같은 순간에 들어온 다음 호버가 이 예약을 먼저 대체할 수 있게 합니다.
                await Task.yield()
                while let preparing, !preparing.isPrepared, !Task.isCancelled, ContinuousClock.now < deadline {
                    try? await Task.sleep(for: .milliseconds(10))
                }
            } onCancel: {
                loading?.cancel()
            }
            guard !Task.isCancelled, let self, hover.fire(owner) else { return }
            // 열려 있던 미리보기는 새 플라이아웃과 겹쳐 사라집니다.
            let swapping = presented != nil
            if swapping { dismissAnimated() } else { dismissImmediately() }
            show(content: content, anchor: anchor, barTop: barTop, on: screen, kind: kind, owner: owner, buttonID: buttonID, rises: !swapping)
        }
    }

    /// 열린 미리보기의 기준 버튼을 `anchor`로 옮기고 패널을 새 자리로 미끄러뜨립니다. 같은 앱의 다른 창 단추로 포인터가 옮겨 갔을 때 씁니다.
    private func moveAnchor(to anchor: CGRect, buttonID: String) {
        guard let current = presented, current.kind == .preview else { return }
        presented?.buttonID = buttonID
        guard current.anchor != anchor else { return }
        let cardFrame = FlyoutPlacement.frame(
            size: current.chrome.cardSize, anchor: anchor, barTop: current.barTop, screenFrame: current.screen.frame)
        presented?.anchor = anchor
        presented?.cardFrame = cardFrame
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.reduceMotion ? 0 : DesignTokens.Motion.fast
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0, 1)
            current.panel.animator().setFrame(current.chrome.panelFrame(forCardFrame: cardFrame), display: true)
        }
    }

    /// 포인터가 owner의 버튼을 떠났을 때 부릅니다. 열기 예약을 취소하고, 플라이아웃이 열려 있으면 닫기를 예약합니다.
    /// 다른 owner의 미리보기로 바꾸려던 예약을 취소한 경우에도 그 미리보기의 닫기를 예약합니다.
    /// 같은 앱의 다른 단추로 포인터가 이미 들어왔으면(`buttonID`가 지금 올라간 버튼이 아니면) 아무 일도 하지 않습니다.
    func hoverEnded(owner: String, buttonID: String? = nil) {
        guard presented?.kind != .menu else { return }
        if let hoveredButton, hoveredButton != (buttonID ?? owner) { return }
        hoveredButton = nil
        let exit = hover.exit(owner, open: presented?.owner)
        if exit.cancelsPending { openTask?.cancel() }
        if exit.schedulesClose || (exit.cancelsPending && presented != nil) { scheduleClose(leavingButton: true) }
    }

    private func flyoutHoverChanged(_ inside: Bool) {
        guard presented?.kind != .menu else { return }
        if inside {
            // 플라이아웃에 닿으면 지나오며 스친 다른 버튼의 열기 예약도 취소합니다.
            closeTask?.cancel()
            openTask?.cancel()
            hover.cancel()
        } else {
            scheduleClose(leavingButton: true)
        }
    }

    /// 열려 있는 플라이아웃의 닫기를 예약합니다. 미리보기는 설정한 시간을, 이름표는 `closeDelay`를 기다립니다.
    /// 버튼과 미리보기 사이(8pt 간격)를 오가는 동안 닫히거나 깜빡이지 않도록, 미리보기에서 버튼으로 돌아가는 경우를 포함해 둘 중 하나를 떠난 경우에는 `Motion.fast` 이상 기다립니다.
    private func scheduleClose(leavingButton: Bool = false) {
        closeTask?.cancel()
        var delay = DesignTokens.Motion.closeDelay
        if presented?.kind == .preview {
            delay = previewCloseDelay()
            if leavingButton { delay = max(delay, DesignTokens.Motion.fast) }
        }
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.dismissAnimated()
        }
    }

    private func cancelTimers() {
        openTask?.cancel()
        closeTask?.cancel()
        hover.cancel()
    }

    private func dismissImmediately() {
        guard let current = presented else { return }
        HoverKeyTap.shared.clear(kind: .previewWindow)
        dismissChild(returningKey: false, animated: false)
        presented = nil
        removeKeyMonitors()
        (current.content as? FlyoutDismissible)?.flyoutDidDismiss()
        current.panel.orderOut(nil)
    }

    // MARK: Esc와 바깥 클릭

    private static let clickEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

    private func installKeyMonitors() {
        removeKeyMonitors()
        if presented?.kind == .menu {
            installClickMonitors()
            installActivationObserver()
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode else { return event }
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, let current = self.presented else { return false }
                if let child = self.child, NSApp.keyWindow === child.panel {
                    self.closeSubmenu()
                    return true
                }
                let consumed = NSApp.keyWindow === current.panel
                self.close()
                return consumed
            }
            return consumed ? nil : event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode else { return }
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// 우클릭 메뉴가 열려 있는 동안 메뉴 밖을 누르면 닫습니다. 누름은 아래 뷰에 그대로 전달됩니다.
    private func installClickMonitors() {
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.clickEvents) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, let current = self.presented, event.window !== current.panel,
                   event.window !== self.child?.panel { self.close() }
            }
            return event
        }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: Self.clickEvents) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// 우클릭 메뉴가 열려 있는 동안 다른 앱이 앞으로 나오면 메뉴를 닫습니다.
    private func installActivationObserver() {
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func removeKeyMonitors() {
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        localClickMonitor = nil
        globalClickMonitor = nil
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        if let globalKeyMonitor { NSEvent.removeMonitor(globalKeyMonitor) }
        localKeyMonitor = nil
        globalKeyMonitor = nil
    }

    private static let escapeKeyCode: UInt16 = 53
}

// MARK: - 재질

/// 플라이아웃 재질을 입힌 패널 내용입니다. 카드(그림자·테두리·모서리)와 그 주변 그림자 여백으로 이루어집니다.
/// 아래쪽 여백은 작업표시줄과의 간격(`space8`)이라 패널이 작업표시줄을 덮지 않습니다.
private final class FlyoutChrome: NSView {
    var onHover: ((Bool) -> Void)?

    private let shadowSpec: TaskbarMetrics.Shadow
    private let card: CardView
    private let shadowWindow: ShadowWindow
    private var windowObservers: [NSObjectProtocol] = []
    private let content: NSView
    private(set) var cardSize: CGSize

    private var sideInset: CGFloat { shadowSpec.blur }
    private var bottomInset: CGFloat { DesignTokens.space8 }

    init(content: NSView, kind: FlyoutKind) {
        let isTooltip = kind == .tooltip
        let shadow = isTooltip ? TaskbarMetrics.shadowTooltip : TaskbarMetrics.shadowFlyout
        self.shadowSpec = shadow
        self.content = content
        let radius = isTooltip ? DesignTokens.radiusSm : DesignTokens.radiusMd
        let size = content.fittingSize
        cardSize = size
        card = CardView(radius: radius)
        shadowWindow = ShadowWindow(radius: radius, shadow: shadow)
        super.init(frame: CGRect(
            x: 0, y: 0, width: size.width + 2 * shadow.blur, height: size.height + shadow.blur + DesignTokens.space8))

        card.frame = CGRect(x: sideInset, y: bottomInset, width: size.width, height: size.height)
        addSubview(card)

        let clip = NSView(frame: card.bounds)
        clip.autoresizingMask = [.width, .height]
        clip.wantsLayer = true
        clip.layer?.cornerRadius = radius
        clip.layer?.masksToBounds = true
        card.addSubview(clip)

        let settings = Theme.surfaceSettings
        let background: NSView = Theme.prefersSolidSurfaces
            ? FillView(color: settings.taskbarColor(DesignTokens.flyoutBgSolid))
            : AcrylicView(tint: settings.taskbarColor(DesignTokens.flyoutBg), recipe: .standard)
        background.frame = clip.bounds
        background.autoresizingMask = [.width, .height]
        clip.addSubview(background)

        content.frame = clip.bounds
        content.autoresizingMask = [.width, .height]
        clip.addSubview(content)

        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// 내용의 새 크기에 맞춰 카드와 뷰 크기를 바꿉니다.
    func refit() {
        let size = content.fittingSize
        guard size != cardSize else { return }
        cardSize = size
        setFrameSize(CGSize(width: size.width + 2 * shadowSpec.blur, height: size.height + shadowSpec.blur + DesignTokens.space8))
        card.frame = CGRect(x: sideInset, y: bottomInset, width: size.width, height: size.height)
        placeShadow()
    }

    /// 그림자 창을 패널의 자식 창으로 붙입니다. 자식 창은 패널과 함께 움직이고, 나타나고, 사라집니다.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        guard let window else { return }
        window.addChildWindow(shadowWindow, ordered: .below)
        windowObservers = [NSWindow.didResizeNotification, NSWindow.didMoveNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeShadow() }
            }
        }
        placeShadow()
    }

    private func placeShadow() {
        guard let window else { return }
        shadowWindow.appearance = window.appearance
        shadowWindow.place(around: window.convertToScreen(card.convert(card.bounds, to: nil)))
    }

    /// 카드가 `cardFrame`에 놓이도록 하는 패널 프레임입니다.
    func panelFrame(forCardFrame cardFrame: CGRect) -> CGRect {
        CGRect(
            x: cardFrame.minX - sideInset, y: cardFrame.minY - bottomInset,
            width: cardSize.width + 2 * sideInset, height: cardSize.height + shadowSpec.blur + bottomInset)
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

/// 플라이아웃 카드의 그림자만 그리는 창입니다. 클릭과 포인터는 그대로 아래 창으로 통과합니다.
/// 그림자가 작업표시줄 위까지 퍼져도 작업표시줄 버튼을 가리지 않도록 플라이아웃 패널과 따로 둡니다.
/// 그림자는 카드 바깥에만 그립니다. 카드 안쪽에 깔리면 Acrylic 흐림이 그림자까지 흐려 표면이 어두워집니다.
private final class ShadowWindow: NSPanel {
    private let shadowView: ShadowView
    private let margin: CGFloat

    init(radius: CGFloat, shadow: TaskbarMetrics.Shadow) {
        margin = shadow.blur * 2 + shadow.offsetY
        shadowView = ShadowView(radius: radius, shadow: shadow, margin: margin)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = shadowView
    }

    /// 화면 좌표의 카드 사각형 둘레에 그림자가 들어갈 만큼 창을 놓습니다.
    func place(around card: CGRect) {
        setFrame(card.insetBy(dx: -margin, dy: -margin), display: true)
        shadowView.needsDisplay = true
    }

}

/// `ShadowWindow`의 내용입니다. 가운데 카드 자리를 비우고 둘레에 그림자를 그립니다.
private final class ShadowView: NSView {
    private let radius: CGFloat
    private let shadowSpec: TaskbarMetrics.Shadow
    private let margin: CGFloat
    private let shadowLayer = CALayer()
    private let shadowMask = CAShapeLayer()

    init(radius: CGFloat, shadow: TaskbarMetrics.Shadow, margin: CGFloat) {
        self.radius = radius
        self.shadowSpec = shadow
        self.margin = margin
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer else { return }
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let cardRect = bounds.insetBy(dx: margin, dy: margin)
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        shadowLayer.frame = bounds
        shadowLayer.shadowColor = NSColor.black.cgColor
        shadowLayer.shadowOpacity = Float(isDark ? shadowSpec.darkAlpha : shadowSpec.lightAlpha)
        shadowLayer.shadowOffset = CGSize(width: 0, height: -shadowSpec.offsetY)
        shadowLayer.shadowRadius = shadowSpec.blur / 2
        shadowLayer.shadowPath = cardPath
        let outside = CGMutablePath()
        outside.addRect(bounds)
        outside.addPath(cardPath)
        shadowMask.frame = bounds
        shadowMask.fillRule = .evenOdd
        shadowMask.path = outside
        shadowLayer.mask = shadowMask
        if shadowLayer.superlayer !== layer { layer.addSublayer(shadowLayer) }
        CATransaction.commit()
    }
}

/// 테두리와 모서리를 그리는 뷰입니다. 테두리는 화면 픽셀 1개 두께이고, 대비 증가가 켜지면 1pt입니다.
/// 외형이 바뀌면 `updateLayer`가 색을 다시 정합니다.
private final class CardView: NSView {
    private let radius: CGFloat

    init(radius: CGFloat) {
        self.radius = radius
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.cornerRadius = radius
            layer.borderWidth = Theme.increaseContrast ? 1 : 1 / (window?.backingScaleFactor ?? 2)
            layer.borderColor = Theme.stroke(DesignTokens.flyoutStroke).cgColor
        }
    }

    override func layout() {
        super.layout()
        needsDisplay = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }
}

/// 토큰 색으로 칠하는 뷰입니다. 외형이 바뀌면 색을 다시 정합니다.
private final class FillView: NSView {
    private let color: ThemedColor

    init(color: ThemedColor) {
        self.color = color
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Theme.color(color).cgColor
        }
    }
}

/// 보이기 전에 채울 내용이 있는 플라이아웃 내용 뷰입니다.
@MainActor
protocol FlyoutPreparing: AnyObject {
    /// 내용 채우기를 시작하고 그 작업을 돌려줍니다.
    func beginPreparing() -> Task<Void, Never>?
    var isPrepared: Bool { get }
}
