import AppKit
import TaskbarCore

/// 털 색별로 칠한 시트 이미지입니다. 시트는 16×16 프레임 3열 3행이고 그림은 왼쪽을 봅니다.
/// 레이어는 털 색 시트 하나를 내용으로 두고 `contentsRect`로 프레임을 고릅니다.
@MainActor
enum CatSprites {
    nonisolated static let size = 16
    nonisolated static let columns = 3
    nonisolated static let rows = 3

    /// 털 색별 시트입니다. 시트를 읽지 못하면 비어 있습니다.
    static let sheets: [CatCoat: CGImage] = load()

    /// (열, 행) 프레임의 `contentsRect`입니다. 행 0이 시트 맨 위이고, 단위 좌표는 아래가 y=0입니다.
    nonisolated static func contentsRect(column: Int, row: Int) -> CGRect {
        let width = 1 / CGFloat(columns), height = 1 / CGFloat(rows)
        return CGRect(x: CGFloat(column) * width, y: CGFloat(rows - 1 - row) * height, width: width, height: height)
    }

    private static func load() -> [CatCoat: CGImage] {
        guard let url = Bundle.main.url(forResource: "kitty-brown-sheet", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let rgba = pixels(of: sheet)
        else { return [:] }
        let (width, height) = (sheet.width, sheet.height)
        var result: [CatCoat: CGImage] = [:]
        for coat in CatCoat.allCases {
            result[coat] = image(from: CatPalette.recolor(rgba, to: coat), width: width, height: height)
                .flatMap(nativeCopy(of:))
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

    /// 이미지를 자기 픽셀 버퍼를 가진 BGRA(premultiplied first, little-endian) 이미지로 다시 그립니다.
    private static func nativeCopy(of image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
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
    let sheet: CGImage
    let column: Int
    let row: Int
    let origin: CGPoint
    let mirrored: Bool
    /// 스프라이트 사각형 중 보이는 부분입니다. 스프라이트 좌표(왼쪽 아래가 0,0)입니다.
    let visible: CGRect

    static func == (lhs: CatLook, rhs: CatLook) -> Bool {
        lhs.sheet === rhs.sheet && lhs.column == rhs.column && lhs.row == rhs.row && lhs.origin == rhs.origin && lhs.mirrored == rhs.mirrored
            && lhs.visible == rhs.visible
    }
}

/// 고양이 패널의 내용입니다. 고양이마다 레이어 하나를 두고, 모습이 바뀐 고양이만 고칩니다.
/// 시트 이미지는 털 색이 바뀔 때만 넣고, 프레임은 `contentsRect`만 바꿔 Core Animation이 이미지를 다시 준비하지 않게 합니다.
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
        if pair.sprite.contents.map({ $0 as AnyObject }) !== look.sheet {
            pair.sprite.contents = look.sheet
        }
        pair.sprite.contentsRect = CatSprites.contentsRect(column: look.column, row: look.row)
        pair.sprite.transform = look.mirrored ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
    }
}
