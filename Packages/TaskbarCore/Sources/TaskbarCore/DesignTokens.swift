import CoreGraphics

public struct RGBA: Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
}

public struct ThemedColor: Sendable {
    public var light: RGBA
    public var dark: RGBA

    public init(light: RGBA, dark: RGBA) {
        self.light = light; self.dark = dark
    }
}

/// design/project/tokens.json 의 값을 옮긴 상수. 값은 DesignTokensTests 가 JSON 과 대조합니다.
public enum DesignTokens {
    public static let surface = ThemedColor(
        light: RGBA(r: 243 / 255, g: 243 / 255, b: 243 / 255, a: 1),
        dark: RGBA(r: 32 / 255, g: 32 / 255, b: 32 / 255, a: 1))
    public static let taskbarBg = ThemedColor(
        light: RGBA(r: 238 / 255, g: 238 / 255, b: 238 / 255, a: 0.85),
        dark: RGBA(r: 28 / 255, g: 28 / 255, b: 28 / 255, a: 0.85))
    public static let taskbarBgSolid = ThemedColor(
        light: RGBA(r: 238 / 255, g: 238 / 255, b: 238 / 255, a: 1),
        dark: RGBA(r: 28 / 255, g: 28 / 255, b: 28 / 255, a: 1))
    public static let taskbarStroke = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.08),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.08))
    public static let buttonHover = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.7),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.06))
    public static let buttonActive = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.7),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.06))
    public static let buttonActiveHover = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.95),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.1))
    public static let buttonPressed = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.35),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.03))
    public static let buttonStroke = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.06),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.07))
    public static let indicatorRest = ThemedColor(
        light: RGBA(r: 122 / 255, g: 122 / 255, b: 122 / 255, a: 1),
        dark: RGBA(r: 158 / 255, g: 158 / 255, b: 158 / 255, a: 1))
    public static let accent = ThemedColor(
        light: RGBA(r: 0 / 255, g: 95 / 255, b: 184 / 255, a: 1),
        dark: RGBA(r: 96 / 255, g: 205 / 255, b: 255 / 255, a: 1))
    public static let accentSubtle = ThemedColor(
        light: RGBA(r: 204 / 255, g: 228 / 255, b: 247 / 255, a: 1),
        dark: RGBA(r: 0 / 255, g: 61 / 255, b: 107 / 255, a: 1))
    public static let onAccent = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1),
        dark: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 1))
    public static let textPrimary = ThemedColor(
        light: RGBA(r: 26 / 255, g: 26 / 255, b: 26 / 255, a: 1),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1))
    public static let textSecondary = ThemedColor(
        light: RGBA(r: 92 / 255, g: 92 / 255, b: 92 / 255, a: 1),
        dark: RGBA(r: 197 / 255, g: 197 / 255, b: 197 / 255, a: 1))
    public static let textDisabled = ThemedColor(
        light: RGBA(r: 160 / 255, g: 160 / 255, b: 160 / 255, a: 1),
        dark: RGBA(r: 110 / 255, g: 110 / 255, b: 110 / 255, a: 1))
    public static let flyoutBg = ThemedColor(
        light: RGBA(r: 249 / 255, g: 249 / 255, b: 249 / 255, a: 0.92),
        dark: RGBA(r: 44 / 255, g: 44 / 255, b: 44 / 255, a: 0.94))
    public static let flyoutBgSolid = ThemedColor(
        light: RGBA(r: 249 / 255, g: 249 / 255, b: 249 / 255, a: 1),
        dark: RGBA(r: 44 / 255, g: 44 / 255, b: 44 / 255, a: 1))
    public static let flyoutStroke = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.06),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.09))
    public static let itemHover = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.04),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.06))
    public static let itemPressed = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.025),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.04))
    public static let divider = ThemedColor(
        light: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 0.08),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 0.08))
    public static let thumbPlaceholder = ThemedColor(
        light: RGBA(r: 227 / 255, g: 227 / 255, b: 227 / 255, a: 1),
        dark: RGBA(r: 58 / 255, g: 58 / 255, b: 58 / 255, a: 1))
    public static let focusOuter = ThemedColor(
        light: RGBA(r: 26 / 255, g: 26 / 255, b: 26 / 255, a: 1),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1))
    public static let focusInner = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1),
        dark: RGBA(r: 0 / 255, g: 0 / 255, b: 0 / 255, a: 1))
    public static let badgeBg = ThemedColor(
        light: RGBA(r: 196 / 255, g: 43 / 255, b: 28 / 255, a: 1),
        dark: RGBA(r: 196 / 255, g: 43 / 255, b: 28 / 255, a: 1))
    public static let badgeFg = ThemedColor(
        light: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1),
        dark: RGBA(r: 255 / 255, g: 255 / 255, b: 255 / 255, a: 1))
    public static let closeHover = ThemedColor(
        light: RGBA(r: 196 / 255, g: 43 / 255, b: 28 / 255, a: 1),
        dark: RGBA(r: 196 / 255, g: 43 / 255, b: 28 / 255, a: 1))

    public static let allColors: [String: ThemedColor] = [
        "surface": surface,
        "taskbarBg": taskbarBg,
        "taskbarBgSolid": taskbarBgSolid,
        "taskbarStroke": taskbarStroke,
        "buttonHover": buttonHover,
        "buttonActive": buttonActive,
        "buttonActiveHover": buttonActiveHover,
        "buttonPressed": buttonPressed,
        "buttonStroke": buttonStroke,
        "indicatorRest": indicatorRest,
        "accent": accent,
        "accentSubtle": accentSubtle,
        "onAccent": onAccent,
        "textPrimary": textPrimary,
        "textSecondary": textSecondary,
        "textDisabled": textDisabled,
        "flyoutBg": flyoutBg,
        "flyoutBgSolid": flyoutBgSolid,
        "flyoutStroke": flyoutStroke,
        "itemHover": itemHover,
        "itemPressed": itemPressed,
        "divider": divider,
        "thumbPlaceholder": thumbPlaceholder,
        "focusOuter": focusOuter,
        "focusInner": focusInner,
        "badgeBg": badgeBg,
        "badgeFg": badgeFg,
        "closeHover": closeHover,
    ]

    public static let space2: CGFloat = 2
    public static let space4: CGFloat = 4
    public static let space8: CGFloat = 8
    public static let space12: CGFloat = 12
    public static let space16: CGFloat = 16
    public static let radiusSm: CGFloat = 4
    public static let radiusMd: CGFloat = 8
    public static let radiusFull: CGFloat = 9999
    public static let taskbarHeight: CGFloat = 48
    public static let buttonHeight: CGFloat = 40
    public static let buttonMinWidth: CGFloat = 44
    public static let buttonMaxWidth: CGFloat = 200
    public static let buttonPaddingX: CGFloat = 10
    public static let iconSize: CGFloat = 24
    public static let iconSizeSmall: CGFloat = 16
    public static let indicatorWidthRest: CGFloat = 6
    public static let indicatorWidthActive: CGFloat = 16
    public static let indicatorHeight: CGFloat = 3
    public static let thumbWidth: CGFloat = 224
    public static let thumbHeight: CGFloat = 126
    public static let menuItemHeight: CGFloat = 32
    public static let menuMinWidth: CGFloat = 220
    public static let closeSize: CGFloat = 24
    public static let badgeSize: CGFloat = 16
    public static let taskbarHeightCompact: CGFloat = 32
    public static let buttonHeightCompact: CGFloat = 28
    public static let buttonMinWidthCompact: CGFloat = 32
    public static let buttonPaddingXCompact: CGFloat = 8
    public static let iconSizeCompact: CGFloat = 16
    public static let acrylicBlur: CGFloat = 30

    public static let allSizes: [String: CGFloat] = [
        "space2": space2,
        "space4": space4,
        "space8": space8,
        "space12": space12,
        "space16": space16,
        "radiusSm": radiusSm,
        "radiusMd": radiusMd,
        "radiusFull": radiusFull,
        "taskbarHeight": taskbarHeight,
        "buttonHeight": buttonHeight,
        "buttonMinWidth": buttonMinWidth,
        "buttonMaxWidth": buttonMaxWidth,
        "buttonPaddingX": buttonPaddingX,
        "iconSize": iconSize,
        "iconSizeSmall": iconSizeSmall,
        "indicatorWidthRest": indicatorWidthRest,
        "indicatorWidthActive": indicatorWidthActive,
        "indicatorHeight": indicatorHeight,
        "thumbWidth": thumbWidth,
        "thumbHeight": thumbHeight,
        "menuItemHeight": menuItemHeight,
        "menuMinWidth": menuMinWidth,
        "closeSize": closeSize,
        "badgeSize": badgeSize,
        "taskbarHeightCompact": taskbarHeightCompact,
        "buttonHeightCompact": buttonHeightCompact,
        "buttonMinWidthCompact": buttonMinWidthCompact,
        "buttonPaddingXCompact": buttonPaddingXCompact,
        "iconSizeCompact": iconSizeCompact,
        "acrylicBlur": acrylicBlur,
    ]

    /// 시간(초). README 의 모션 표와 같은 값입니다.
    public enum Motion {
        public static let fast = 0.083
        public static let normal = 0.167
        public static let reorder = 0.25
        public static let hoverDelay = 0.5
        public static let closeDelay = 0.3
    }
}
