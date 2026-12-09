import Foundation

/// 작업 표시줄 정렬 방식이다.
public enum Alignment: String, Codable, Sendable {
    case leading, center
}

/// 버튼을 작게 줄이는 시점이다.
public enum SmallButtons: String, Codable, Sendable {
    case never, whenFull, always
}

/// 사용자가 바꿀 수 있는 설정 값이다. 저장된 JSON에 없는 키는 기본값으로 읽는다.
public struct TaskbarSettings: Codable, Equatable, Sendable {
    public var hideDock: Bool
    public var showOnlyOwnScreenWindows: Bool
    public var alignment: Alignment
    public var showLabels: Bool
    public var smallButtons: SmallButtons
    /// 미리보기를 열기까지 포인터를 올려 두는 시간(밀리초)이다. `previewDelayRange` 안으로 맞춘다.
    public var previewDelayMs: Int {
        didSet { previewDelayMs = Self.clampedDelay(previewDelayMs) }
    }

    public static let previewDelayRange = 0...2000
    public static let defaultPreviewDelayMs = 500

    private static func clampedDelay(_ value: Int) -> Int {
        min(max(value, previewDelayRange.lowerBound), previewDelayRange.upperBound)
    }

    public init(
        hideDock: Bool = false,
        showOnlyOwnScreenWindows: Bool = false,
        alignment: Alignment = .leading,
        showLabels: Bool = true,
        smallButtons: SmallButtons = .never,
        previewDelayMs: Int = TaskbarSettings.defaultPreviewDelayMs
    ) {
        self.hideDock = hideDock
        self.showOnlyOwnScreenWindows = showOnlyOwnScreenWindows
        self.alignment = alignment
        self.showLabels = showLabels
        self.smallButtons = smallButtons
        self.previewDelayMs = Self.clampedDelay(previewDelayMs)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TaskbarSettings()
        hideDock = try container.decodeIfPresent(Bool.self, forKey: .hideDock) ?? defaults.hideDock
        showOnlyOwnScreenWindows = try container.decodeIfPresent(Bool.self, forKey: .showOnlyOwnScreenWindows)
            ?? defaults.showOnlyOwnScreenWindows
        alignment = try container.decodeIfPresent(Alignment.self, forKey: .alignment) ?? defaults.alignment
        showLabels = try container.decodeIfPresent(Bool.self, forKey: .showLabels) ?? defaults.showLabels
        smallButtons = try container.decodeIfPresent(SmallButtons.self, forKey: .smallButtons) ?? defaults.smallButtons
        previewDelayMs = Self.clampedDelay(
            try container.decodeIfPresent(Int.self, forKey: .previewDelayMs) ?? defaults.previewDelayMs)
    }
}
