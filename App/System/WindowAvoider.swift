import AppKit
import TaskbarCore

/// 작업표시줄이 있는 화면에서 아래쪽에 배치된 창의 아래 변을 작업표시줄 바로 위에 맞춘다. 앱마다 손쉬운 사용 알림을 받고,
/// 손쉬운 사용 읽기, 쓰기, 알림 등록은 메인 액터 밖에서 한다. 앱을 처음 관찰할 때와 `reevaluateAll()`을 부를 때는
/// 이미 있는 창도 한 번 훑어 조정한다.
@MainActor
final class WindowAvoider {
    private struct WindowKey: Hashable {
        let pid: Int32
        let identity: CFHashCode
    }

    private struct Inspection: Sendable {
        /// 읽은 창 프레임(손쉬운 사용 좌표)입니다.
        let frame: CGRect
        /// 맞춘 뒤의 프레임(손쉬운 사용 좌표)입니다. 바꿀 필요가 없으면 nil입니다.
        let target: CGRect?
        /// 조정 뒤 `fitted`에 기록할 내용입니다.
        let fitUpdate: FitUpdate
    }

    /// 화면의 지금 `frame`과 `visibleFrame`입니다.
    private struct LiveScreen: Sendable {
        let frame: CGRect
        let visibleFrame: CGRect
    }

    private enum FitUpdate: Sendable {
        case keep
        case fitted(ReservedScreen)
        case cleared
    }

    private static let workspaceNotifications: [Notification.Name] = [
        NSWorkspace.didLaunchApplicationNotification,
        NSWorkspace.didTerminateApplicationNotification,
        NSWorkspace.didActivateApplicationNotification,
    ]
    private static let debounce = Duration.milliseconds(150)
    private nonisolated static let tolerance = 8.0
    private static let maxAdjustments = 3
    private static let adjustmentWindow = Duration.seconds(1)
    private static let windowNotifications = [kAXWindowMovedNotification, kAXWindowResizedNotification]
    private static let appNotifications = [kAXWindowCreatedNotification]

    private let reservedScreens: @MainActor () -> [ReservedScreen]
    private var workspaceObservers: [any NSObjectProtocol] = []
    private var screenObserver: (any NSObjectProtocol)?
    private lazy var registry = AXAppObserverRegistry(
        notifications: WindowAvoider.appNotifications,
        handler: { [weak self] pid, element, notification in
            self?.handle(pid: pid, element: element, notification: notification)
        },
        onRegistered: { [weak self] pid, _ in self?.sweep(pid: pid) })
    private var sweepTasks: [Int32: Task<Void, Never>] = [:]
    private var debounceTasks: [WindowKey: Task<Void, Never>] = [:]
    private var adjustments: [WindowKey: [ContinuousClock.Instant]] = [:]
    /// 앱이 크기 조정을 거부해 건너뛰는 창과, 그때 읽은 프레임입니다. 프레임이 달라지면 다시 조정합니다.
    private var blocked: [WindowKey: CGRect] = [:]
    /// 이 앱이 막대 높이에 맞춰 둔 창과, 그때 기준이 된 화면입니다. 예약이 바뀌면 이 화면의 옛 경계를 먼저 되돌립니다.
    private var placed: [WindowKey: ReservedScreen] = [:]

    init(reservedScreens: @escaping @MainActor () -> [ReservedScreen]) {
        self.reservedScreens = reservedScreens
    }

    /// 앱이 실행되거나 종료되거나 활성화될 때 관찰자를 맞춘다. 활성화 때는 손쉬운 사용 권한 변화도 반영한다.
    /// 화면 구성이나 해상도가 바뀌면 열린 창을 다시 살핀다.
    func start() {
        stop()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reevaluateAll() }
        }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = Self.workspaceNotifications.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.syncObservers() }
            }
        }
        syncObservers()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(center.removeObserver)
        workspaceObservers = []
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        removeAllObservers()
    }

    /// 관찰자를 실행 중인 일반 앱에 맞춘다. 손쉬운 사용 권한이 없으면 모두 걷어낸다.
    private func syncObservers() {
        guard AccessibilityPermission.isGranted else {
            removeAllObservers()
            return
        }
        let ownPid = ProcessInfo.processInfo.processIdentifier
        let alive = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && !$0.isTerminated }
                .map(\.processIdentifier)
        ).subtracting([ownPid])
        for pid in registry.pids.subtracting(alive) { forgetWindows(pid: pid) }
        registry.sync(pids: alive)
    }

    /// 이미 열려 있는 일반 창을 모두 다시 살펴, 작업표시줄 화면의 아래 가장자리에 붙은 창을 조정한다.
    /// 작업표시줄 화면이나 막대 높이가 바뀐 뒤에 부른다.
    func reevaluateAll() {
        for pid in registry.pids { sweep(pid: pid) }
    }

    /// 앱의 창을 메인 액터 밖에서 읽어 이동·크기 알림을 등록하고, 각 창을 한 번씩 조정한다.
    private func sweep(pid: Int32) {
        sweepTasks[pid]?.cancel()
        sweepTasks[pid] = Task { [weak self] in
            let windows = await Task.detached { AXElement(application: pid).elements(kAXWindowsAttribute) }.value
            guard !Task.isCancelled, let self else { return }
            if let observer = registry.observer(for: pid) {
                for window in windows { observer.addInBackground(Self.windowNotifications, to: window) }
            }
            for window in windows {
                guard !Task.isCancelled else { return }
                await adjust(window, key: WindowKey(pid: pid, identity: window.identity))
            }
        }
    }

    private func removeAllObservers() {
        registry.removeAll()
        sweepTasks.values.forEach { $0.cancel() }
        sweepTasks = [:]
        debounceTasks.values.forEach { $0.cancel() }
        debounceTasks = [:]
        adjustments = [:]
        blocked = [:]
        placed = [:]
    }

    private func forgetWindows(pid: Int32) {
        sweepTasks.removeValue(forKey: pid)?.cancel()
        for key in debounceTasks.keys where key.pid == pid { debounceTasks.removeValue(forKey: key)?.cancel() }
        adjustments = adjustments.filter { $0.key.pid != pid }
        blocked = blocked.filter { $0.key.pid != pid }
        placed = placed.filter { $0.key.pid != pid }
    }

    private func handle(pid: Int32, element: AXElement, notification: String) {
        if notification == kAXWindowCreatedNotification, let observer = registry.observer(for: pid) {
            observer.addInBackground(Self.windowNotifications, to: element)
        }
        let key = WindowKey(pid: pid, identity: element.identity)
        debounceTasks[key]?.cancel()
        debounceTasks[key] = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled, let self else { return }
            self.debounceTasks[key] = nil
            await self.adjust(element, key: key)
        }
    }

    private func adjust(_ window: AXElement, key: WindowKey) async {
        guard AccessibilityPermission.isGranted, let primaryHeight = NSScreen.screens.first?.frame.height else { return }
        let screens = reservedScreens()
        let previous = placed[key]
        let liveScreens = NSScreen.screens.map { LiveScreen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        guard !screens.isEmpty || previous != nil else { return }
        let inspection = await Task.detached {
            Self.inspect(window, screens: screens, liveScreens: liveScreens, previous: previous, primaryScreenHeight: primaryHeight)
        }.value
        guard let inspection else { return }
        switch inspection.fitUpdate {
        case .keep: break
        case .fitted(let screen): placed[key] = screen
        case .cleared: placed[key] = nil
        }
        guard let target = inspection.target else {
            blocked[key] = nil
            return
        }
        if blocked[key] == inspection.frame { return }
        blocked[key] = nil
        guard allowAdjustment(key) else {
            blocked[key] = inspection.frame
            return
        }
        await Task.detached { window.setFrame(target) }.value
    }

    /// 1초 안에 `maxAdjustments`번을 넘기지 않으면 이번 조정을 기록하고 true를 돌려준다.
    private func allowAdjustment(_ key: WindowKey) -> Bool {
        let now = ContinuousClock.now
        var recent = (adjustments[key] ?? []).filter { now - $0 < Self.adjustmentWindow }
        guard recent.count < Self.maxAdjustments else {
            adjustments[key] = recent
            return false
        }
        recent.append(now)
        adjustments[key] = recent
        return true
    }

    /// 일반 창이 전체 화면이 아니면 작업표시줄 예약에 맞춘 프레임을 계산한다. `previous`는 이 창을 맞춰 둔 화면이다.
    private nonisolated static func inspect(
        _ window: AXElement, screens: [ReservedScreen], liveScreens: [LiveScreen], previous: ReservedScreen?, primaryScreenHeight: Double
    ) -> Inspection? {
        let subrole: String? = window.attribute(kAXSubroleAttribute)
        guard subrole == kAXStandardWindowSubrole else { return nil }
        let fullScreen: Bool? = window.attribute("AXFullScreen")
        guard fullScreen != true else { return nil }
        guard let axFrame = window.frame else { return nil }
        let frame = ScreenCoordinates.flipped(axFrame, primaryScreenHeight: primaryScreenHeight)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let current = screens.first { $0.frame.contains(center) }
        let previous = previous.flatMap { $0.frame.contains(center) ? $0 : nil }
        guard current != nil || previous != nil else {
            return Inspection(frame: axFrame, target: nil, fitUpdate: .cleared)
        }
        let liveVisible = liveScreens.first { $0.frame.contains(center) }?.visibleFrame ?? frame
        let result = WindowAvoidance.reconciledFrame(
            window: frame, previous: previous, current: current, liveVisibleFrame: liveVisible, tolerance: tolerance)
        let fitUpdate: FitUpdate = if result.fittedToCurrent, let current {
            .fitted(current)
        } else if previous != nil && previous == current {
            .keep
        } else {
            .cleared
        }
        let target = result.frame.map {
            ScreenCoordinates.flipped($0, primaryScreenHeight: primaryScreenHeight)
        }
        return Inspection(frame: axFrame, target: target, fitUpdate: fitUpdate)
    }
}
