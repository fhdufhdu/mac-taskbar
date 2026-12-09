import Foundation

/// 작업 표시줄에 고정한 앱의 번들 ID를 순서대로 가진 목록입니다.
public struct PinList: Codable, Equatable, Sendable {
    public private(set) var bundleIDs: [String]

    public init(bundleIDs: [String] = []) {
        self.bundleIDs = []
        for id in bundleIDs { pin(id) }
    }

    public init(from decoder: Decoder) throws {
        let ids = try decoder.container(keyedBy: CodingKeys.self).decode([String].self, forKey: .bundleIDs)
        self.init(bundleIDs: ids)
    }

    private enum CodingKeys: String, CodingKey {
        case bundleIDs
    }

    public func contains(_ id: String) -> Bool {
        bundleIDs.contains(id)
    }

    /// 이미 있는 ID는 무시합니다. `index`가 없거나 범위 밖이면 끝에 붙입니다.
    public mutating func pin(_ id: String, at index: Int? = nil) {
        guard !contains(id) else { return }
        if let index, bundleIDs.indices.contains(index) {
            bundleIDs.insert(id, at: index)
        } else {
            bundleIDs.append(id)
        }
    }

    public mutating func unpin(_ id: String) {
        bundleIDs.removeAll { $0 == id }
    }

    /// 목록에 없는 ID는 무시합니다. `index`가 범위 밖(음수 포함)이면 끝으로 옮깁니다.
    public mutating func move(_ id: String, to index: Int) {
        guard let from = bundleIDs.firstIndex(of: id) else { return }
        bundleIDs.remove(at: from)
        if (0...bundleIDs.count).contains(index) {
            bundleIDs.insert(id, at: index)
        } else {
            bundleIDs.append(id)
        }
    }

    /// Dock 설정의 `persistent-apps` 순서대로 번들 ID를 읽습니다. 번들 ID가 없거나 중복인 항목은 건너뜁니다.
    public static func importing(dockPlist: [String: Any]) -> PinList {
        var list = PinList()
        let tiles = dockPlist["persistent-apps"] as? [[String: Any]] ?? []
        for tile in tiles {
            guard let data = tile["tile-data"] as? [String: Any],
                  let id = data["bundle-identifier"] as? String else { continue }
            list.pin(id)
        }
        return list
    }
}
