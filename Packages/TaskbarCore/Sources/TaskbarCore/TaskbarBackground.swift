import Foundation

public extension RGBA {
    /// `#RRGGBB` 형식의 색입니다. 형식이 맞지 않으면 nil입니다.
    init?(hex: String, alpha: Double = 1) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            r: Double((value >> 16) & 0xFF) / 255,
            g: Double((value >> 8) & 0xFF) / 255,
            b: Double(value & 0xFF) / 255,
            a: alpha)
    }

    /// 알파를 뺀 `#RRGGBB` 문자열입니다.
    var hex: String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// WCAG 2.2 상대 휘도입니다. 알파는 보지 않습니다.
    var relativeLuminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// 두 색의 WCAG 2.2 대비율(1~21)입니다.
    static func contrastRatio(_ a: RGBA, _ b: RGBA) -> Double {
        let (hi, lo) = (max(a.relativeLuminance, b.relativeLuminance), min(a.relativeLuminance, b.relativeLuminance))
        return (hi + 0.05) / (lo + 0.05)
    }
}

public extension TaskbarSettings {
    /// `base`의 알파는 두고, 사용자 색을 정한 모드만 색을 바꾼 작업표시줄 배경색입니다.
    func taskbarColor(_ base: ThemedColor) -> ThemedColor {
        func apply(_ hex: String?, to color: RGBA) -> RGBA { hex.flatMap { RGBA(hex: $0, alpha: color.a) } ?? color }
        return ThemedColor(light: apply(taskbarColorLight, to: base.light), dark: apply(taskbarColorDark, to: base.dark))
    }
}
