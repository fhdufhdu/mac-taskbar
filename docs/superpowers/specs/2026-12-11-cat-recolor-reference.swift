import AppKit

// 원본 갈색 고양이 시트를 밝기 순서대로 여러 털 색 팔레트에 옮겨 칠합니다.
let src = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))!
let w = src.pixelsWide, h = src.pixelsHigh

struct RGBA: Hashable { var r, g, b, a: Int }
func px(_ x: Int, _ y: Int) -> RGBA {
    var p = [Int](repeating: 0, count: 4)
    src.getPixel(&p, atX: x, y: y)
    return RGBA(r: p[0], g: p[1], b: p[2], a: p[3])
}
func lum(_ c: RGBA) -> Double { 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b) }

var colors = Set<RGBA>()
for y in 0..<h { for x in 0..<w { let c = px(x, y); if c.a > 0 { colors.insert(c) } } }
let sorted = colors.sorted { lum($0) < lum($1) }
print("palette", sorted.count, sorted.map { String(format: "#%02X%02X%02X", $0.r, $0.g, $0.b) })

// 털 색마다 어두운 색 → 밝은 색 순서의 기준점입니다. 원본 색의 밝기 순위를 이 사이에서 보간해 고릅니다.
let variants: [(String, [(Int, Int, Int)])] = [
    ("brown", []),
    ("ginger", [(0x5A, 0x24, 0x10), (0xC0, 0x5A, 0x1E), (0xF2, 0x9A, 0x3C), (0xFF, 0xD3, 0x8A)]),
    ("gray", [(0x2A, 0x2A, 0x33), (0x6B, 0x6E, 0x7A), (0xA8, 0xAC, 0xB8), (0xE2, 0xE4, 0xEA)]),
    ("black", [(0x0E, 0x0E, 0x14), (0x24, 0x24, 0x2E), (0x3C, 0x3C, 0x4A), (0x5E, 0x5E, 0x70)]),
    ("white", [(0x6E, 0x66, 0x62), (0xC8, 0xC0, 0xBA), (0xEE, 0xEA, 0xE4), (0xFF, 0xFF, 0xFF)]),
    ("cream", [(0x6A, 0x4A, 0x30), (0xC8, 0x9E, 0x6E), (0xEA, 0xCC, 0x9E), (0xFF, 0xF0, 0xD4)]),
]

func ramp(_ stops: [(Int, Int, Int)], _ t: Double) -> (Int, Int, Int) {
    let f = t * Double(stops.count - 1)
    let i = min(Int(f), stops.count - 2), k = f - Double(i)
    let a = stops[i], b = stops[i + 1]
    func mix(_ p: Int, _ q: Int) -> Int { Int((Double(p) + (Double(q) - Double(p)) * k).rounded()) }
    return (mix(a.0, b.0), mix(a.1, b.1), mix(a.2, b.2))
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let minL = lum(sorted.first!), maxL = lum(sorted.last!)
for (name, stops) in variants {
    let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    for y in 0..<h {
        for x in 0..<w {
            var c = px(x, y)
            // 눈처럼 아주 어두운 색은 그대로 둡니다.
            if c.a > 0, !stops.isEmpty, lum(c) > 40 {
                let t = (lum(c) - minL) / (maxL - minL)
                let n = ramp(stops, t)
                c = RGBA(r: n.0, g: n.1, b: n.2, a: c.a)
            }
            var p = [c.r, c.g, c.b, c.a]
            out.setPixel(&p, atX: x, y: y)
        }
    }
    try! out.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent("kitty-\(name).png"))
}
print("ok")
