/// 고양이 털 색입니다. `allCases` 순서가 고양이 배정 순서입니다.
public enum CatCoat: Int, CaseIterable, Sendable {
    case brown, ginger, gray, black, white, cream
}

/// 갈색 고양이 이미지를 밝기 순서대로 다른 털 색에 옮겨 칠합니다.
public enum CatPalette {
    private typealias RGB = (r: Int, g: Int, b: Int)

    /// 밝기 40 이하는 눈처럼 아주 어두운 색으로 보고 바꾸지 않는 기준입니다.
    private static let darkLimit = 40.0

    /// 검은 고양이의 눈 색입니다.
    private static let blackCoatEye: RGB = (0xF2, 0xC9, 0x4C)

    /// 어두운 색에서 밝은 색 순서의 기준점입니다. brown은 원본이라 비어 있습니다.
    private static func stops(for coat: CatCoat) -> [RGB] {
        switch coat {
        case .brown: []
        case .ginger: [(0x5A, 0x24, 0x10), (0xC0, 0x5A, 0x1E), (0xF2, 0x9A, 0x3C), (0xFF, 0xD3, 0x8A)]
        case .gray: [(0x2A, 0x2A, 0x33), (0x6B, 0x6E, 0x7A), (0xA8, 0xAC, 0xB8), (0xE2, 0xE4, 0xEA)]
        case .black: [(0x0E, 0x0E, 0x14), (0x24, 0x24, 0x2E), (0x3C, 0x3C, 0x4A), (0x5E, 0x5E, 0x70)]
        case .white: [(0x6E, 0x66, 0x62), (0xC8, 0xC0, 0xBA), (0xEE, 0xEA, 0xE4), (0xFF, 0xFF, 0xFF)]
        case .cream: [(0x6A, 0x4A, 0x30), (0xC8, 0x9E, 0x6E), (0xEA, 0xCC, 0x9E), (0xFF, 0xF0, 0xD4)]
        }
    }

    private static func brightness(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double {
        0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)
    }

    /// 기준점 사이를 `t`(0...1)만큼 선형 보간합니다.
    private static func ramp(_ stops: [RGB], _ t: Double) -> RGB {
        let f = t * Double(stops.count - 1)
        let i = min(Int(f), stops.count - 2)
        let k = f - Double(i)
        let a = stops[i], b = stops[i + 1]
        func mix(_ p: Int, _ q: Int) -> Int { Int((Double(p) + (Double(q) - Double(p)) * k).rounded()) }
        return (mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b))
    }

    /// 행 우선 RGBA8 바이트를 `coat` 털 색으로 바꿔 같은 길이로 돌려줍니다.
    /// 밝기 최소·최대는 입력의 불투명하고 밝기 40 초과인 픽셀에서 구합니다.
    public static func recolor(_ rgba: [UInt8], to coat: CatCoat) -> [UInt8] {
        let stops = stops(for: coat)
        guard !stops.isEmpty else { return rgba }

        var minL = Double.infinity, maxL = -Double.infinity
        for i in stride(from: 0, to: rgba.count - 3, by: 4) where rgba[i + 3] > 0 {
            let l = brightness(rgba[i], rgba[i + 1], rgba[i + 2])
            if l > darkLimit {
                minL = min(minL, l)
                maxL = max(maxL, l)
            }
        }
        let span = maxL - minL

        var out = rgba
        for i in stride(from: 0, to: rgba.count - 3, by: 4) where rgba[i + 3] > 0 {
            let l = brightness(rgba[i], rgba[i + 1], rgba[i + 2])
            let color: RGB
            if l > darkLimit {
                color = ramp(stops, span > 0 ? (l - minL) / span : 0)
            } else if coat == .black {
                color = blackCoatEye
            } else {
                continue
            }
            out[i] = UInt8(color.r)
            out[i + 1] = UInt8(color.g)
            out[i + 2] = UInt8(color.b)
        }
        return out
    }
}
