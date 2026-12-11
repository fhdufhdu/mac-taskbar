import AppKit
import SwiftUI
import TaskbarCore

/// 털 색별로 칠한 16×16 프레임 이미지입니다. 시트는 3열 3행이고 그림은 왼쪽을 봅니다.
@MainActor
enum CatSprites {
    nonisolated static let size = 16

    /// `frames[coat][row][column]`입니다. 시트를 읽지 못하면 비어 있습니다.
    static let frames: [CatCoat: [[CGImage]]] = load()

    private static func load() -> [CatCoat: [[CGImage]]] {
        guard let url = Bundle.main.url(forResource: "kitty-brown-sheet", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let rgba = pixels(of: sheet)
        else { return [:] }
        let (width, height) = (sheet.width, sheet.height)
        var result: [CatCoat: [[CGImage]]] = [:]
        for coat in CatCoat.allCases {
            guard let image = image(from: CatPalette.recolor(rgba, to: coat), width: width, height: height) else { continue }
            result[coat] = (0..<height / size).map { row in
                (0..<width / size).compactMap { column in
                    image.cropping(to: CGRect(x: column * size, y: row * size, width: size, height: size))
                }
            }
        }
        return result
    }

    /// 행 우선 RGBA8 픽셀입니다.
    private static func pixels(of image: CGImage) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? data : nil
    }

    private static func image(from rgba: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// 시뮬레이션과 직전 시각을 보관합니다. 뷰가 다시 만들어져도 고양이 상태가 이어집니다.
@MainActor
final class CatSimBox {
    /// 한 번에 진행할 최대 시간입니다. 잠자기·멈춤 뒤에 고양이가 순간이동하지 않게 합니다.
    private static let maxStep: TimeInterval = 0.1

    var sim: CatSim
    private var lastDate: Date?

    init(sim: CatSim) {
        self.sim = sim
    }

    func advance(to date: Date, world: CatWorld) {
        let dt = lastDate.map { min(max(date.timeIntervalSince($0), 0), Self.maxStep) } ?? 0
        lastDate = date
        sim.step(dt: dt, world: world)
    }
}

/// 한 마리를 그릴 이미지와 자리입니다. 좌표는 패널 좌표(아래가 y=0)입니다.
struct CatSprite {
    let image: CGImage
    let origin: CGPoint
    let mirrored: Bool
    /// 이 y보다 위에 있는 부분만 그립니다. nil이면 전부 그립니다.
    let visibleFromY: CGFloat?
}

/// 고양이 패널의 내용입니다. 초당 최대 30번 시뮬레이션을 진행하고 그립니다.
struct CatOverlayView: View {
    let box: CatSimBox
    /// 지금의 세계를 만듭니다. 막대 레이아웃이 없으면 nil입니다.
    let world: @MainActor () -> CatWorld?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let sprites = advance(to: timeline.date)
            Canvas { context, size in
                for sprite in sprites { Self.draw(sprite, in: &context, height: size.height) }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// 시뮬레이션을 `date`까지 진행하고 그릴 목록을 만듭니다.
    /// 휴지통 안 고양이는 휴지통 아이콘 위쪽 절반보다 위에 있는 부분만 보입니다.
    private func advance(to date: Date) -> [CatSprite] {
        guard let world = world() else { return [] }
        box.advance(to: date, world: world)
        return box.sim.cats.compactMap { cat in
            let frame = box.sim.frame(for: cat)
            guard let rows = CatSprites.frames[cat.coat], rows.indices.contains(frame.row),
                  rows[frame.row].indices.contains(frame.column) else { return nil }
            return CatSprite(
                image: rows[frame.row][frame.column], origin: cat.position, mirrored: cat.facingRight,
                visibleFromY: cat.inTrash ? world.trash.map { $0.minY + $0.height / 2 } : nil)
        }
    }

    /// 패널 좌표를 Canvas 좌표(위가 y=0)로 옮겨 그립니다.
    private nonisolated static func draw(_ sprite: CatSprite, in context: inout GraphicsContext, height: CGFloat) {
        let side = CGFloat(CatSprites.size)
        let rect = CGRect(x: sprite.origin.x, y: height - sprite.origin.y - side, width: side, height: side)
        let image = Image(decorative: sprite.image, scale: 1, orientation: sprite.mirrored ? .upMirrored : .up)
            .interpolation(.none)
        if let visibleFromY = sprite.visibleFromY {
            context.drawLayer { layer in
                layer.clip(to: Path(CGRect(x: 0, y: 0, width: rect.maxX + side, height: height - visibleFromY)))
                layer.draw(image, in: rect)
            }
        } else {
            context.draw(image, in: rect)
        }
    }
}
