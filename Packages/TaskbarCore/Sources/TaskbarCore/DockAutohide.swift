import Foundation

/// 독의 자동 가리기, 아이콘 크기, 위치 설정 값이다. `nil`은 키가 없다는 뜻이다.
public struct DockPrefsSnapshot: Codable, Equatable, Sendable {
    public var autohide: Bool?
    public var autohideDelay: Double?
    public var tileSize: Double?
    public var orientation: String?

    public init(autohide: Bool?, autohideDelay: Double?, tileSize: Double? = nil, orientation: String? = nil) {
        self.autohide = autohide
        self.autohideDelay = autohideDelay
        self.tileSize = tileSize
        self.orientation = orientation
    }
}

/// 독을 작업표시줄 뒤에 둘 때 쓰는 값과 되돌릴 값을 계산한다.
/// 독은 자동 가리기로 숨어 화면 자리를 차지하지 않는다. Mission Control이 독을 꺼내거나 아이콘이 튀어 오를 때는
/// 가장 작은 아이콘(16pt)으로 화면 아래에 나타나, 한 층 위의 작업표시줄이 가린다.
public enum DockAutohide {
    public static let hiddenDelay: Double = 1000
    public static let hiddenTileSize: Double = 16
    public static let hiddenOrientation = "bottom"

    public static func hiddenValues() -> DockPrefsSnapshot {
        DockPrefsSnapshot(
            autohide: true, autohideDelay: hiddenDelay,
            tileSize: hiddenTileSize, orientation: hiddenOrientation)
    }

    public static func isApplied(_ current: DockPrefsSnapshot) -> Bool {
        current == hiddenValues()
    }

    /// 저장된 원래 값이 없고 현재 값이 숨김 상태가 아닐 때만 현재 값을 원래 값으로 저장한다.
    public static func shouldSaveOriginal(current: DockPrefsSnapshot, saved: DockPrefsSnapshot?) -> Bool {
        saved == nil && !isApplied(current)
    }

    /// 저장된 원래 값이 없는데 현재 값이 숨김 상태이면 키를 지워 기본 상태로 되돌려야 한다.
    public static func shouldClearHiddenValues(current: DockPrefsSnapshot, saved: DockPrefsSnapshot?) -> Bool {
        saved == nil && isApplied(current)
    }
}
