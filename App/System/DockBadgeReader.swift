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
    private var cache = Cache()

    /// 읽을 때마다 다시 구하지 않고 다음 읽기에 넘기는 값입니다.
    private struct Cache: Sendable {
        /// Dock 프로세스입니다. 읽기에 실패하면 비워 다음 읽기에서 다시 찾습니다.
        var dock: pid_t?
        /// Dock이 준 URL별로 표준화한 URL입니다. 마지막 읽기에 있던 항목만 둡니다.
        var urls: [URL: URL] = [:]
        /// 직전 판독에서 Dock 항목이 놓인 줄의 좌표입니다. Dock이 움직이는 중인지 가릅니다.
        var dockRest: CGFloat?
    }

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
        let previous = cache
        let (state, next) = await Task.detached {
            var cache = previous
            let state = Self.readState(&cache)
            if state == nil { cache.dock = nil }
            return (state, cache)
        }.value
        cache = next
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
    private nonisolated static func readState(_ cache: inout Cache) -> State? {
        guard let items = dockItems(&cache) else { return nil }
        var state = State()
        var frames: [URL: CGRect] = [:]
        var urls: [URL: URL] = [:]
        for item in items {
            guard let read = item.attributes(["AXURL", "AXStatusLabel", "AXFrame"]) else { return nil }
            guard let rawURL: URL = read.value("AXURL"),
                  let url = cache.urls[rawURL] ?? DockURL.normalized(rawURL) else { continue }
            urls[rawURL] = url
            switch read.status("AXStatusLabel") {
            case .failed: return nil
            case .absent: break
            case .value(let label): state.badges[url] = label
            }
            frames[url] = read.rect("AXFrame")
        }
        cache.urls = urls
        (state.bouncing, cache.dockRest) = DockBounce.settledBouncing(frames, previousRest: cache.dockRest)
        return state
    }

    /// 진짜 Dock의 모든 목록(앱, 최근 항목, 폴더, 휴지통)에 있는 항목입니다. Dock 프로세스가 없거나 읽기가 실패하면 nil입니다.
    private nonisolated static func dockItems(_ cache: inout Cache) -> [AXElement]? {
        cache.dock = cache.dock
            ?? NSRunningApplication.runningApplications(withBundleIdentifier: dockBundleIdentifier).first?.processIdentifier
        guard let dock = cache.dock,
            let children: [AXUIElement] = AXElement(application: dock).attribute(kAXChildrenAttribute)
        else { return nil }
        var items: [AXElement] = []
        for list in children.map(AXElement.init) {
            guard let read = list.attributes([kAXRoleAttribute, kAXChildrenAttribute]) else { return nil }
            guard read.value(kAXRoleAttribute) == kAXListRole else { continue }
            guard let listItems: [AXUIElement] = read.value(kAXChildrenAttribute) else { return nil }
            items += listItems.map(AXElement.init)
        }
        return items
    }
}
