import AppKit
import TaskbarCore

/// 진짜 Dock의 알림 배지를 손쉬운 사용으로 읽어 2초마다 갱신한다. 읽기는 메인 액터 밖에서 하며,
/// 손쉬운 사용 권한이 없으면 손쉬운 사용 호출 없이 배지가 없는 것으로 다룬다.
/// Dock은 배지가 바뀌어도 손쉬운 사용 알림을 보내지 않아 주기적으로 읽는다.
@MainActor
final class DockBadgeReader {
    private static let interval = Duration.seconds(2)
    private nonisolated static let dockBundleIdentifier = "com.apple.dock"

    private var task: Task<Void, Never>?
    private var onChange: (@MainActor (_ badges: [URL: String]) -> Void)?
    private var currentBadges: [URL: String] = [:]

    /// 읽은 배지가 이전과 다를 때만 `onChange`를 부른다.
    func start(onChange: @escaping @MainActor (_ badges: [URL: String]) -> Void) {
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
            publish(currentBadges.isEmpty ? currentBadges : [:])
            return
        }
        let badges = await Task.detached { Self.readBadges() }.value
        guard !Task.isCancelled else { return }
        // 읽기에 실패하면 이전 배지를 유지한다.
        publish(AccessibilityPermission.isGranted ? (badges ?? currentBadges) : [:])
    }

    private func publish(_ badges: [URL: String]) {
        guard badges != currentBadges else { return }
        currentBadges = badges
        onChange?(badges)
    }

    /// Dock의 항목 목록을 한 번 훑어 앱 URL별 배지 문자열을 읽는다. 배지가 없는 항목은 넣지 않는다.
    /// Dock 프로세스가 없거나 읽기가 실패하거나 시간 안에 끝나지 않으면 nil이다.
    private nonisolated static func readBadges() -> [URL: String]? {
        guard let items = dockItems() else { return nil }
        var badges: [URL: String] = [:]
        for item in items {
            switch item.status("AXStatusLabel") {
            case .failed: return nil
            case .absent: continue
            case .value(let label):
                let rawURL: AnyObject? = item.attribute("AXURL")
                guard let url = DockURL.normalized(rawURL) else { continue }
                badges[url] = label
            }
        }
        return badges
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
