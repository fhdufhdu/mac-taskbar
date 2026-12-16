import Foundation

/// 작업 표시줄 정렬 방식이다.
public enum Alignment: String, Codable, Sendable {
    case leading, center
}

/// 버튼을 작게 줄이는 시점이다.
public enum SmallButtons: String, Codable, Sendable {
    case never, whenFull, always
}

/// 앱 전체의 모양이다. `system`은 시스템 설정을 따른다.
public enum AppearanceMode: String, Codable, Sendable {
    case system, light, dark
}

/// 같은 앱의 창 단추를 앱 단추 하나로 합치는 시점이다.
public enum CombineButtons: String, Codable, Sendable {
    case always, whenFull, never
}

/// 우클릭 메뉴나 미리보기의 모양이다. `taskbar`면 작업표시줄과 같은 모양을 따른다.
public enum FlyoutAppearance: String, Codable, Sendable {
    case taskbar, light, dark
}

/// 사용자가 바꿀 수 있는 설정 값이다. 저장된 JSON에 없는 키는 기본값으로 읽는다.
public struct TaskbarSettings: Codable, Equatable, Sendable {
    public var hideDock: Bool
    public var showOnlyOwnScreenWindows: Bool
    public var alignment: Alignment
    public var combineButtons: CombineButtons
    public var smallButtons: SmallButtons
    /// 미리보기를 열기까지 포인터를 올려 두는 시간(밀리초)이다. `previewDelayRange` 안으로 맞춘다.
    public var previewDelayMs: Int {
        didSet { previewDelayMs = Self.clampedDelay(previewDelayMs) }
    }

    /// 포인터가 버튼과 미리보기를 모두 벗어난 뒤 미리보기가 닫히기까지의 시간(밀리초)이다. `previewDelayRange` 안으로 맞춘다.
    public var previewCloseDelayMs: Int {
        didSet { previewCloseDelayMs = Self.clampedDelay(previewCloseDelayMs) }
    }
    public var appearance: AppearanceMode
    /// 포인터를 올린 채 누르는 Q·W 단축키를 쓰는지 여부이다.
    public var hoverKeysEnabled: Bool
    /// Rectangle의 아래쪽 화면 간격을 작업표시줄 높이로 맞출지 여부이다.
    public var rectangleGap: Bool
    /// 우클릭 메뉴(하위 메뉴 포함)의 모양이다.
    public var menuAppearance: FlyoutAppearance
    /// 창 미리보기와 창 목록의 모양이다.
    public var previewAppearance: FlyoutAppearance
    /// 라이트 모드 작업표시줄 배경색(`#RRGGBB`)이다. nil이면 기본 색이다.
    public var taskbarColorLight: String?
    /// 다크 모드 작업표시줄 배경색(`#RRGGBB`)이다. nil이면 기본 색이다.
    public var taskbarColorDark: String?

    /// 미리보기를 띄우지 않은 동안에도 맨 앞 창을 캡처해 두는지 여부이다.
    public var captureWindowsInBackground: Bool
    /// 작업표시줄 고양이를 보여주는지 여부이다.
    public var catsEnabled: Bool
    /// 작업표시줄 고양이 수이다. `catCountRange` 안으로 맞춘다.
    public var catCount: Int {
        didSet { catCount = Self.clampedCatCount(catCount) }
    }
    /// 고양이가 나올 화면의 UUID 문자열 목록이다. 비어 있으면 주 화면이다. 중복은 처음 것만 남긴다.
    public var catDisplays: [String] {
        didSet { catDisplays = Self.deduplicated(catDisplays) }
    }

    /// 이전 버전이 저장한 키다. `showLabels`가 false였으면 `.always`로, true였으면 `.never`로 옮긴다.
    private enum LegacyKeys: String, CodingKey {
        case showLabels
    }

    public static let previewDelayRange = 0...2000
    public static let catCountRange = 1...5
    public static let defaultCatCount = 2
    public static let defaultPreviewDelayMs = 500
    public static let defaultPreviewCloseDelayMs = 300

    /// `#RRGGBB` 형식이 아니면 nil(기본 색)로 둔다.
    private static func validColor(_ value: String??) -> String? {
        guard let value = value ?? nil, RGBA(hex: value) != nil else { return nil }
        return value
    }

    private static func clampedDelay(_ value: Int) -> Int {
        min(max(value, previewDelayRange.lowerBound), previewDelayRange.upperBound)
    }

    private static func clampedCatCount(_ value: Int) -> Int {
        min(max(value, catCountRange.lowerBound), catCountRange.upperBound)
    }

    private static func deduplicated(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    public init(
        hideDock: Bool = false,
        showOnlyOwnScreenWindows: Bool = false,
        alignment: Alignment = .leading,
        combineButtons: CombineButtons = .never,
        smallButtons: SmallButtons = .never,
        previewDelayMs: Int = TaskbarSettings.defaultPreviewDelayMs,
        previewCloseDelayMs: Int = TaskbarSettings.defaultPreviewCloseDelayMs,
        appearance: AppearanceMode = .system,
        hoverKeysEnabled: Bool = true,
        rectangleGap: Bool = false,
        taskbarColorLight: String? = nil,
        taskbarColorDark: String? = nil,
        menuAppearance: FlyoutAppearance = .taskbar,
        previewAppearance: FlyoutAppearance = .taskbar,
        captureWindowsInBackground: Bool = true,
        catsEnabled: Bool = false,
        catCount: Int = TaskbarSettings.defaultCatCount,
        catDisplays: [String] = []
    ) {
        self.hideDock = hideDock
        self.showOnlyOwnScreenWindows = showOnlyOwnScreenWindows
        self.alignment = alignment
        self.combineButtons = combineButtons
        self.smallButtons = smallButtons
        self.previewDelayMs = Self.clampedDelay(previewDelayMs)
        self.previewCloseDelayMs = Self.clampedDelay(previewCloseDelayMs)
        self.appearance = appearance
        self.hoverKeysEnabled = hoverKeysEnabled
        self.rectangleGap = rectangleGap
        self.taskbarColorLight = Self.validColor(taskbarColorLight)
        self.taskbarColorDark = Self.validColor(taskbarColorDark)
        self.menuAppearance = menuAppearance
        self.previewAppearance = previewAppearance
        self.captureWindowsInBackground = captureWindowsInBackground
        self.catsEnabled = catsEnabled
        self.catCount = Self.clampedCatCount(catCount)
        self.catDisplays = Self.deduplicated(catDisplays)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TaskbarSettings()
        hideDock = try container.decodeIfPresent(Bool.self, forKey: .hideDock) ?? defaults.hideDock
        showOnlyOwnScreenWindows = try container.decodeIfPresent(Bool.self, forKey: .showOnlyOwnScreenWindows)
            ?? defaults.showOnlyOwnScreenWindows
        alignment = try container.decodeIfPresent(Alignment.self, forKey: .alignment) ?? defaults.alignment
        if let stored = try? container.decodeIfPresent(CombineButtons.self, forKey: .combineButtons) {
            combineButtons = stored
        } else if let legacyShowLabels = try? decoder.container(keyedBy: LegacyKeys.self)
            .decodeIfPresent(Bool.self, forKey: .showLabels) {
            combineButtons = legacyShowLabels ? .never : .always
        } else {
            combineButtons = defaults.combineButtons
        }
        smallButtons = try container.decodeIfPresent(SmallButtons.self, forKey: .smallButtons) ?? defaults.smallButtons
        previewDelayMs = Self.clampedDelay(
            try container.decodeIfPresent(Int.self, forKey: .previewDelayMs) ?? defaults.previewDelayMs)
        previewCloseDelayMs = Self.clampedDelay(
            try container.decodeIfPresent(Int.self, forKey: .previewCloseDelayMs) ?? defaults.previewCloseDelayMs)
        appearance = (try? container.decodeIfPresent(AppearanceMode.self, forKey: .appearance)) ?? defaults.appearance
        hoverKeysEnabled = try container.decodeIfPresent(Bool.self, forKey: .hoverKeysEnabled) ?? defaults.hoverKeysEnabled
        rectangleGap = try container.decodeIfPresent(Bool.self, forKey: .rectangleGap) ?? defaults.rectangleGap
        taskbarColorLight = Self.validColor(try? container.decodeIfPresent(String.self, forKey: .taskbarColorLight))
        taskbarColorDark = Self.validColor(try? container.decodeIfPresent(String.self, forKey: .taskbarColorDark))
        menuAppearance = (try? container.decodeIfPresent(FlyoutAppearance.self, forKey: .menuAppearance)) ?? defaults.menuAppearance
        previewAppearance = (try? container.decodeIfPresent(FlyoutAppearance.self, forKey: .previewAppearance))
            ?? defaults.previewAppearance
        captureWindowsInBackground = try container.decodeIfPresent(Bool.self, forKey: .captureWindowsInBackground)
            ?? defaults.captureWindowsInBackground
        catsEnabled = try container.decodeIfPresent(Bool.self, forKey: .catsEnabled) ?? defaults.catsEnabled
        catCount = Self.clampedCatCount(
            try container.decodeIfPresent(Int.self, forKey: .catCount) ?? defaults.catCount)
        catDisplays = Self.deduplicated(
            try container.decodeIfPresent([String].self, forKey: .catDisplays) ?? defaults.catDisplays)
    }
}
