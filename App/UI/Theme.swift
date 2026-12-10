import AppKit
import SwiftUI
import TaskbarCore

/// 디자인 토큰을 AppKit·SwiftUI 색으로 바꾸고 접근성 표시 설정을 읽는 진입점.
/// 대비 증가가 켜지면 `taskbarStroke`, `flyoutStroke`, `buttonStroke`는 `textSecondary` 색을 돌려줍니다.
/// 이 규칙은 `stroke(_:)`에만 있으므로 테두리를 그리는 곳은 `stroke(_:)`를 씁니다.
@MainActor
enum Theme {
    /// 접근성 표시 설정(투명도 줄이기, 대비 증가, 동작 줄이기)이 바뀌면 보냅니다.
    nonisolated static let accessibilityDidChange = Notification.Name("Theme.accessibilityDidChange")

    private static let observer: NSObjectProtocol = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
        object: nil,
        queue: .main
    ) { _ in
        NotificationCenter.default.post(name: accessibilityDidChange, object: nil)
    }

    /// 앱 시작 때 한 번 불러 접근성 설정 변경 알림 전달을 켭니다.
    static func startObservingAccessibility() {
        _ = observer
    }

    /// 앱 전체의 외형을 정합니다. 시스템이면 시스템 설정을 따릅니다.
    static func apply(_ mode: AppearanceMode) {
        switch mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    /// 플라이아웃이 열릴 때 쓰는 배경 재질입니다. 앱이 설정 값을 넣어 둡니다.
    static var backgroundMaterial: BackgroundMaterial = .acrylic

    static var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    static var increaseContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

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

    private static func nsColor(_ v: RGBA) -> NSColor {
        NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: v.a)
    }
}
