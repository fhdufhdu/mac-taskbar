import AppKit

/// 우클릭 메뉴를 보이기 전에 기다리는 동안 클릭이나 Esc가 있었는지 지켜봅니다. 있었으면 그 메뉴 요청은 버립니다.
@MainActor
final class PendingMenuGuard {
    private static let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
    private nonisolated static let escapeKeyCode: UInt16 = 53

    private(set) var isCancelled = false
    private var monitors: [Any] = []

    init() {
        if let local = NSEvent.addLocalMonitorForEvents(matching: Self.events, handler: { [weak self] event in
            let cancels = Self.cancels(type: event.type, keyCode: event.keyCode)
            if cancels { MainActor.assumeIsolated { self?.isCancelled = true } }
            return event
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: Self.events, handler: { [weak self] event in
            let cancels = Self.cancels(type: event.type, keyCode: event.keyCode)
            if cancels { MainActor.assumeIsolated { self?.isCancelled = true } }
        }) { monitors.append(global) }
    }

    /// 기다림을 끝내고 감시를 멈춥니다.
    func finish() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    isolated deinit { finish() }

    private nonisolated static func cancels(type: NSEvent.EventType, keyCode: UInt16) -> Bool {
        type != .keyDown || keyCode == escapeKeyCode
    }
}
