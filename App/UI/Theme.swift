import AppKit
import SwiftUI
import TaskbarCore

/// 디자인 토큰을 AppKit·SwiftUI 색으로 바꾸고 접근성 표시 설정을 읽는 진입점.
/// 대비 증가가 켜지면 `taskbarStroke`, `flyoutStroke`, `buttonStroke`, `buttonStrokeBottom`은 `textSecondary` 색을 돌려줍니다.
/// 이 규칙은 `stroke(_:)`에만 있으므로 테두리를 그리는 곳은 `stroke(_:)`를 씁니다.
@MainActor
enum Theme {
    /// 접근성 표시 설정(투명도 줄이기, 대비 증가, 동작 줄이기)이나 저전력 모드가 바뀌면 보냅니다.
    nonisolated static let accessibilityDidChange = Notification.Name("Theme.accessibilityDidChange")

    private static let observer: NSObjectProtocol = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
        object: nil,
        queue: .main
    ) { _ in
        NotificationCenter.default.post(name: accessibilityDidChange, object: nil)
    }

    private static let powerObserver: NSObjectProtocol = NotificationCenter.default.addObserver(
        forName: .NSProcessInfoPowerStateDidChange,
        object: nil,
        queue: .main
    ) { _ in
        NotificationCenter.default.post(name: accessibilityDidChange, object: nil)
    }

    /// 앱 시작 때 한 번 불러 접근성 설정과 저전력 모드 변경 알림 전달을 켭니다.
    static func startObservingAccessibility() {
        _ = observer
        _ = powerObserver
    }

    /// 앱 전체의 외형을 정합니다. 시스템이면 시스템 설정을 따릅니다.
    static func apply(_ mode: AppearanceMode) {
        switch mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    /// 플라이아웃이 열릴 때 쓰는 배경 재질과 색 설정입니다. 앱이 설정 값을 넣어 둡니다.
    static var surfaceSettings = TaskbarSettings()

    /// 플라이아웃 패널에 줄 외형입니다. nil이면 작업표시줄(앱)의 외형을 따릅니다. 툴팁은 늘 작업표시줄을 따릅니다.
    static func appearance(for kind: FlyoutKind) -> NSAppearance? {
        let mode: FlyoutAppearance = switch kind {
        case .menu: surfaceSettings.menuAppearance
        case .preview: surfaceSettings.previewAppearance
        case .tooltip: .taskbar
        }
        return switch mode {
        case .taskbar: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    static var increaseContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// 반투명 재질 대신 단색 배경을 쓸지 정합니다. 투명도 줄이기, 대비 증가, 저전력 모드 중 하나라도 켜지면 true입니다.
    static var prefersSolidSurfaces: Bool {
        reduceTransparency || increaseContrast || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// 외형(라이트·다크)에 따라 바뀌는 동적 색. 고대비 외형도 같은 라이트·다크 값을 씁니다.
    static func color(_ c: ThemedColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let darkNames: Set<NSAppearance.Name> = [.darkAqua, .accessibilityHighContrastDarkAqua]
            let best = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                                   .accessibilityHighContrastDarkAqua])
            let isDark = best.map(darkNames.contains) ?? false
            return nsColor(isDark ? c.dark : c.light)
        }
    }

    /// 테두리 색. 대비 증가가 켜져 있으면 `textSecondary`를 돌려줍니다.
    static func stroke(_ c: ThemedColor) -> NSColor {
        color(increaseContrast ? DesignTokens.textSecondary : c)
    }

    static func swiftUIColor(_ c: ThemedColor) -> Color { Color(nsColor: color(c)) }
    static func swiftUIStroke(_ c: ThemedColor) -> Color { Color(nsColor: stroke(c)) }

    static func nsColor(_ v: RGBA) -> NSColor {
        NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a)
    }
}
