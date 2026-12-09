import ApplicationServices
import Foundation
import TaskbarCore

/// 앱 메뉴 막대에서 "새 창"에 해당하는 ⌘N 메뉴 항목을 찾습니다. 찾기는 메인 스레드 밖에서 하고 결과를 잠시 보관합니다.
@MainActor
enum NewWindowMenu {
    /// 찾은 메뉴 항목과 그 항목을 찾은 앱의 pid입니다.
    struct Item: Sendable {
        let element: AXElement
        let pid: Int32
    }

    /// 이 시간이 지나면 찾기를 멈추고 항목이 없는 것으로 봅니다.
    private nonisolated static let searchLimit = Duration.milliseconds(300)
    /// 찾은 결과(없음 포함)를 다시 쓰는 시간입니다.
    private static let cacheLifetime = Duration.seconds(5)

    private struct CacheEntry {
        let item: Item?
        let storedAt: ContinuousClock.Instant
    }

    private static var cache: [Int32: CacheEntry] = [:]

    /// 두 곳(찾기와 시간 제한)에서 부르되 처음 부른 값만 이어 줍니다.
    private final class Resumer: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Item?, Never>?

        init(_ continuation: CheckedContinuation<Item?, Never>) { self.continuation = continuation }

        func resume(_ value: Item?) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(returning: value)
        }
    }

    /// 최근에 찾은 결과가 있으면 돌려줍니다. 결과가 "항목 없음"이었으면 `.some(nil)`입니다.
    static func cached(pid: Int32) -> Item?? {
        guard let entry = cache[pid], ContinuousClock.now - entry.storedAt < cacheLifetime else { return nil }
        return .some(entry.item)
    }

    /// `pid` 앱의 ⌘N 항목을 `searchLimit` 안에서 찾습니다. 못 찾거나 시간을 넘기면 nil입니다. 메인 스레드를 막지 않습니다.
    static func lookup(pid: Int32) async -> Item? {
        let found = await withCheckedContinuation { (continuation: CheckedContinuation<Item?, Never>) in
            let resumer = Resumer(continuation)
            Task.detached { resumer.resume(find(pid: pid)) }
            Task.detached {
                try? await Task.sleep(for: searchLimit)
                resumer.resume(nil)
            }
        }
        cache[pid] = CacheEntry(item: found, storedAt: .now)
        return found
    }

    /// 앱의 메뉴 막대를 앞 메뉴부터 훑어 ⌘N 항목 요소를 돌려줍니다. 손쉬운 사용 권한이 없으면 nil입니다.
    private nonisolated static func find(pid: Int32) -> Item? {
        let start = ContinuousClock.now
        func timedOut() -> Bool { ContinuousClock.now - start > searchLimit }
        guard AccessibilityPermission.isGranted,
              let menuBar = AXElement(application: pid).element(kAXMenuBarAttribute) else { return nil }
        // 첫 메뉴는 Apple 메뉴라 건너뜁니다.
        for barItem in menuBar.elements(kAXChildrenAttribute).dropFirst() {
            guard !timedOut() else { return nil }
            guard let menu = barItem.elements(kAXChildrenAttribute).first else { continue }
            let items = menu.elements(kAXChildrenAttribute)
            let candidates = items.map { timedOut() ? MenuItemCandidate(title: "", cmdChar: nil, cmdModifiers: nil, isEnabled: false) : candidate($0) }
            if let index = NewWindowMenuItem.pick(from: candidates) { return Item(element: items[index], pid: pid) }
        }
        return nil
    }

    /// 단축키가 없는 항목은 다른 속성을 읽지 않습니다.
    private nonisolated static func candidate(_ item: AXElement) -> MenuItemCandidate {
        guard case .value(let key) = item.status(kAXMenuItemCmdCharAttribute) else {
            return MenuItemCandidate(title: "", cmdChar: nil, cmdModifiers: nil, isEnabled: false)
        }
        return MenuItemCandidate(
            title: item.attribute(kAXTitleAttribute) ?? "",
            cmdChar: key,
            cmdModifiers: item.attribute(kAXMenuItemCmdModifiersAttribute),
            isEnabled: item.attribute(kAXEnabledAttribute) ?? false)
    }
}
