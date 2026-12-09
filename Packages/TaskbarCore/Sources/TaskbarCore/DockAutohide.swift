import Foundation

/// 독의 자동 가리기 관련 설정 값이다. `nil`은 키가 없다는 뜻이다.
public struct DockPrefsSnapshot: Codable, Equatable, Sendable {
    public var autohide: Bool?
    public var autohideDelay: Double?

    public init(autohide: Bool?, autohideDelay: Double?) {
        self.autohide = autohide
        self.autohideDelay = autohideDelay
    }
}

/// 독을 숨길 때 쓰는 값과 되돌릴 값을 계산한다.
public enum DockAutohide {
    public static let hiddenDelay: Double = 1000

    public static func hiddenValues() -> DockPrefsSnapshot {
        DockPrefsSnapshot(autohide: true, autohideDelay: hiddenDelay)
    }

    public static func restoreValues(original: DockPrefsSnapshot) -> DockPrefsSnapshot {
        original
    }

    public static func isApplied(_ current: DockPrefsSnapshot) -> Bool {
        current == hiddenValues()
    }

    /// 저장된 원래 값이 없고 현재 값이 숨김 상태가 아닐 때만 현재 값을 원래 값으로 저장한다.
    public static func shouldSaveOriginal(current: DockPrefsSnapshot, saved: DockPrefsSnapshot?) -> Bool {
        saved == nil && !isApplied(current)
    }

    /// 저장된 원래 값이 없는데 현재 값이 숨김 상태이면 두 키를 지워 기본 상태로 되돌려야 한다.
    public static func shouldClearHiddenValues(current: DockPrefsSnapshot, saved: DockPrefsSnapshot?) -> Bool {
        saved == nil && isApplied(current)
    }
}
