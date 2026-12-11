import AppKit
import TaskbarCore

/// 진짜 Dock의 항목 상태를 손쉬운 사용으로 0.5초마다 읽습니다. 알림 배지와, 주의를 요청해 튀어 오르는 항목입니다.
/// 읽기는 메인 액터 밖에서 하며, 손쉬운 사용 권한이 없으면 손쉬운 사용 호출 없이 둘 다 없는 것으로 다룹니다.
/// Dock은 배지나 주의 요청이 바뀌어도 손쉬운 사용 알림을 보내지 않아 주기적으로 읽습니다.
/// 튀어 오르는 동작은 1초 남짓 이어지므로 0.5초 간격이면 놓치지 않습니다.
@MainActor
final class DockBadgeReader {
    struct State: Equatable {
        var badges: [URL: String] = [:]
        /// 지금 튀어 오르는 중인 항목의 앱 URL입니다.
        var bouncing: Set<URL> = []
    }

    private static let interval = Duration.milliseconds(500)
    private nonisolated static let dockBundleIdentifier = "com.apple.dock"

    private var task: Task<Void, Never>?
    private var onChange: (@MainActor (State) -> Void)?
    private var current = State()

    /// 읽은 상태가 이전과 다를 때만 `onChange`를 부릅니다.
    func start(onChange: @escaping @MainActor (State) -> Void) {
        stop()
        self.onChange = onChange
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func refresh() async {
        guard AccessibilityPermission.isGranted else {
            publish(State())
            return
        }
        let state = await Task.detached { Self.readState() }.value
        guard !Task.isCancelled else { return }
        // 읽기에 실패하면 이전 상태를 유지합니다.
        publish(AccessibilityPermission.isGranted ? (state ?? current) : State())
    }

    private func publish(_ state: State) {
        guard state != current else { return }
        current = state
        onChange?(state)
    }

    /// Dock의 항목 목록을 한 번 훑어 앱 URL별 배지 문자열과 항목 위치를 읽습니다. 배지가 없는 항목은 배지에 넣지 않습니다.
    /// Dock 프로세스가 없거나 읽기가 실패하거나 시간 안에 끝나지 않으면 nil입니다.
    private nonisolated static func readState() -> State? {
        guard let items = dockItems() else { return nil }
        var state = State()
        var frames: [URL: CGRect] = [:]
        for item in items {
            let rawURL: AnyObject? = item.attribute("AXURL")
            guard let url = DockURL.normalized(rawURL) else { continue }
            switch item.status("AXStatusLabel") {
            case .failed: return nil
            case .absent: break
            case .value(let label): state.badges[url] = label
            }
            if let value: AXValue = item.attribute("AXFrame") {
                var frame = CGRect.zero
                if AXValueGetValue(value, .cgRect, &frame) { frames[url] = frame }
            }
        }
        state.bouncing = DockBounce.bouncing(frames)
        return state
    }

    /// 진짜 Dock의 모든 목록(앱, 최근 항목, 폴더, 휴지통)에 있는 항목입니다. Dock 프로세스가 없거나 읽기가 실패하면 nil입니다.
    private nonisolated static func dockItems() -> [AXElement]? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: dockBundleIdentifier).first,
            let children: [AXUIElement] = AXElement(application: dock.processIdentifier).attribute(kAXChildrenAttribute)
        else { return nil }
        var items: [AXElement] = []
        for list in children.map(AXElement.init) where (list.attribute(kAXRoleAttribute) as String?) == kAXListRole {
            guard let listItems: [AXUIElement] = list.attribute(kAXChildrenAttribute) else { return nil }
            items += listItems.map(AXElement.init)
        }
        return items
    }
}
