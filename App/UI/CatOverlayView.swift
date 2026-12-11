import AppKit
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
    /// 한 번에 진행할 최대 시간입니다. 가장 긴 갱신 간격보다 길고, 잠자기·멈춤 뒤에 고양이가 순간이동하지 않게 합니다.
    private static let maxStep: TimeInterval = 0.3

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

/// 한 마리의 모습입니다. 좌표는 패널 좌표(아래가 y=0)이고 점 단위로 맞춥니다.
struct CatLook: Equatable {
    let image: CGImage
    let origin: CGPoint
    let mirrored: Bool
    /// 스프라이트 사각형 중 보이는 부분입니다. 스프라이트 좌표(왼쪽 아래가 0,0)입니다.
    let visible: CGRect

    static func == (lhs: CatLook, rhs: CatLook) -> Bool {
        lhs.image === rhs.image && lhs.origin == rhs.origin && lhs.mirrored == rhs.mirrored
            && lhs.visible == rhs.visible
    }
}

/// 고양이 패널의 내용입니다. 고양이마다 레이어 하나를 두고, 모습이 바뀐 고양이만 고칩니다.
/// 손쉬운 사용 트리에는 나타나지 않습니다.
final class CatLayerView: NSView {
    /// 고양이마다 보이는 부분만큼 잘라 내는 바깥 레이어와 프레임 이미지를 담은 안쪽 레이어입니다.
    private var layers: [Int: (clip: CALayer, sprite: CALayer)] = [:]
    private var looks: [Int: CatLook] = [:]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        layer = CALayer()
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func accessibilityChildren() -> [Any]? { [] }

    /// 고양이 ID별 모습으로 레이어를 맞춥니다. 없는 고양이의 레이어는 지웁니다. 바뀐 것이 없으면 아무것도 하지 않습니다.
    func render(_ next: [Int: CatLook]) {
        guard let root = layer, next != looks else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for id in layers.keys where next[id] == nil {
            layers[id]?.clip.removeFromSuperlayer()
            layers[id] = nil
            looks[id] = nil
        }
        for (id, look) in next where looks[id] != look {
            let pair = layers[id] ?? makeLayers(in: root)
            layers[id] = pair
            apply(look, to: pair)
            looks[id] = look
        }
        CATransaction.commit()
    }

    private func makeLayers(in root: CALayer) -> (clip: CALayer, sprite: CALayer) {
        let clip = CALayer()
        clip.masksToBounds = true
        let sprite = CALayer()
        let side = CGFloat(CatSprites.size)
        sprite.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        clip.addSublayer(sprite)
        root.addSublayer(clip)
        return (clip, sprite)
    }

    private func apply(_ look: CatLook, to pair: (clip: CALayer, sprite: CALayer)) {
        let side = CGFloat(CatSprites.size)
        pair.clip.frame = look.visible.offsetBy(dx: look.origin.x, dy: look.origin.y)
        pair.sprite.position = CGPoint(x: side / 2 - look.visible.minX, y: side / 2 - look.visible.minY)
        pair.sprite.contents = look.image
        pair.sprite.transform = look.mirrored ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
    }
}
