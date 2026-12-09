import AppKit

/// 앱(pid)마다 손쉬운 사용 알림 관찰자를 만들고, 앱 요소에 알림을 등록한다.
/// 등록은 대상 앱과 통신하므로 메인 액터 밖에서 하고, 실패하면 0.5초, 1초, 2초 뒤에 다시 시도한 뒤 멈춘다.
/// 멈춘 앱은 그 앱이 실행되거나 활성화될 때 다시 시도한다.
@MainActor
final class AXAppObserverRegistry {
    typealias Handler = @MainActor (_ pid: Int32, _ element: AXElement, _ notification: String) -> Void

    private enum State {
        case registering(Task<Void, Never>)
        case registered
        case exhausted
    }

    private struct Slot {
        let observer: AXNotificationObserver
        var state: State
    }

    private static let retryDelays: [Duration] = [.milliseconds(500), .seconds(1), .seconds(2)]
    private static let revivalNotifications: [Notification.Name] = [
        NSWorkspace.didLaunchApplicationNotification,
        NSWorkspace.didActivateApplicationNotification,
    ]

    private let notifications: [String]
    private let handler: Handler
    private let onRegistered: @MainActor (_ pid: Int32, _ observer: AXNotificationObserver) -> Void
    private var slots: [Int32: Slot] = [:]
    private var revivalObservers: [any NSObjectProtocol] = []

    /// - Parameters:
    ///   - notifications: 앱 요소마다 등록할 알림입니다. 모두 등록해야 등록을 마친 것으로 봅니다.
    ///   - handler: 알림이 올 때 부릅니다.
    ///   - onRegistered: 한 앱의 등록을 마쳤을 때 부릅니다.
    init(
        notifications: [String], handler: @escaping Handler,
        onRegistered: @escaping @MainActor (_ pid: Int32, _ observer: AXNotificationObserver) -> Void
    ) {
        self.notifications = notifications
        self.handler = handler
        self.onRegistered = onRegistered
        let center = NSWorkspace.shared.notificationCenter
        revivalObservers = Self.revivalNotifications.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reviveExhausted() }
            }
        }
    }

    isolated deinit {
        revivalObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        removeAll()
    }

    /// 관찰 중인 앱의 pid입니다. 등록을 마치지 못한 앱도 포함합니다.
    var pids: Set<Int32> { Set(slots.keys) }

    /// 등록을 마친 앱의 관찰자입니다.
    func observer(for pid: Int32) -> AXNotificationObserver? {
        guard let slot = slots[pid], case .registered = slot.state else { return nil }
        return slot.observer
    }

    /// 관찰 대상을 `pids`에 맞춘다. 사라진 앱은 걷어내고, 새 앱은 등록을 시작한다.
    func sync(pids: Set<Int32>) {
        for pid in Set(slots.keys).subtracting(pids) { remove(pid: pid) }
        for pid in pids where slots[pid] == nil { add(pid: pid) }
    }

    func removeAll() {
        for pid in Array(slots.keys) { remove(pid: pid) }
    }

    private func add(pid: Int32) {
        guard let observer = AXNotificationObserver(pid: pid, handler: { [weak self] element, notification in
            self?.handler(pid, element, notification)
        }) else { return }
        slots[pid] = Slot(observer: observer, state: .exhausted)
        register(pid: pid)
    }

    private func remove(pid: Int32) {
        guard let slot = slots.removeValue(forKey: pid) else { return }
        if case .registering(let task) = slot.state { task.cancel() }
        slot.observer.invalidate()
    }

    private func reviveExhausted() {
        for (pid, slot) in slots {
            if case .exhausted = slot.state { register(pid: pid) }
        }
    }

    private func register(pid: Int32) {
        guard let observer = slots[pid]?.observer else { return }
        let notifications = notifications
        let task = Task { [weak self] in
            let element = AXElement(application: pid)
            var delays = Self.retryDelays[...]
            while true {
                let registered = await Task.detached {
                    // 하나가 실패해도 나머지를 모두 등록해 본다.
                    !notifications.map { observer.add($0, to: element) }.contains(false)
                }.value
                guard !Task.isCancelled, let self else { return }
                if registered {
                    self.slots[pid]?.state = .registered
                    self.onRegistered(pid, observer)
                    return
                }
                guard let delay = delays.popFirst() else {
                    self.slots[pid]?.state = .exhausted
                    return
                }
                try? await Task.sleep(for: delay)
                if Task.isCancelled { return }
            }
        }
        slots[pid]?.state = .registering(task)
    }
}
