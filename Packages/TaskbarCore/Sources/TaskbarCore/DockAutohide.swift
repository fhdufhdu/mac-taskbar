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
/// 독은 화면 아래에 가장 작은 아이콘(16pt)으로 늘 떠 있고, 한 층 위의 작업표시줄이 독과 튀어 오르는 아이콘을 가린다.
public enum DockAutohide {
    public static let hiddenTileSize: Double = 16
    public static let hiddenOrientation = "bottom"

    /// `original`에서 독을 작업표시줄 뒤에 두는 데 필요한 값만 바꾼다.
    public static func hiddenValues(original: DockPrefsSnapshot) -> DockPrefsSnapshot {
        DockPrefsSnapshot(
            autohide: false, autohideDelay: original.autohideDelay,
            tileSize: hiddenTileSize, orientation: hiddenOrientation)
    }

    public static func isApplied(_ current: DockPrefsSnapshot) -> Bool {
        current == hiddenValues(original: current)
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
