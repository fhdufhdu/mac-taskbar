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

    /// 끌어 놓은 앱을 `index` 자리에 놓습니다. `index`는 현재 목록 기준 삽입 위치입니다.
    /// 이미 고정한 앱이면 옮기고, 아니면 그 자리에 새로 고정합니다.
    public mutating func place(_ id: String, atInsertionIndex index: Int) {
        guard let from = bundleIDs.firstIndex(of: id) else {
            pin(id, at: index)
            return
        }
        move(id, to: index > from ? index - 1 : index)
    }

    /// 고정한 앱을 `offset`칸 옮깁니다. 목록 끝을 넘으면 끝에서 멈춥니다. 고정하지 않은 ID는 무시합니다.
    public mutating func movePinned(_ id: String, by offset: Int) {
        guard let from = bundleIDs.firstIndex(of: id) else { return }
        move(id, to: min(max(from + offset, 0), bundleIDs.count - 1))
    }

    /// 끌고 있는 x(막대 안 좌표)가 고정 영역 안이면 삽입 인덱스(x보다 가운데가 왼쪽에 있는 고정 버튼의 수)를, 밖이면 nil을 돌려줍니다.
    /// 고정 영역은 첫 버튼 왼쪽 끝에서 고정·비고정 구분선(`pinDividerX`)과 그 오른쪽 여백(첫 비고정 버튼 왼쪽 끝)까지입니다.
    /// 구분선이 없으면 마지막 고정 버튼 오른쪽 끝 + 버튼 하나까지입니다. 휴지통 구분선(`trashDividerX`) 오른쪽은 영역이 아닙니다.
    public static func dropIndex(
        dragX: CGFloat, buttonFrames: [CGRect], pinnedCount: Int,
        pinDividerX: CGFloat? = nil, trashDividerX: CGFloat? = nil
    ) -> Int? {
        guard let first = buttonFrames.first else { return nil }
        let pinned = buttonFrames.prefix(pinnedCount)
        let lastPinned = pinned.last ?? first
        var areaEnd = pinned.isEmpty ? first.maxX : lastPinned.maxX + lastPinned.width
        if let pinDividerX { areaEnd = pinDividerX + TaskbarLayout.dividerWidth + DesignTokens.space4 }
        if let trashDividerX { areaEnd = min(areaEnd, trashDividerX) }
        guard dragX >= first.minX, dragX <= areaEnd else { return nil }
        return pinned.filter { $0.midX < dragX }.count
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
