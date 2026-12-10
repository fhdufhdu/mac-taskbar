import AppKit
import SwiftUI
import TaskbarCore

/// Fluent Acrylic을 흉내 낸 배경입니다. 뒤 창을 흐리게 한 층 위에 `tint` 색을 밝기 혼합으로 덮고, 2% 노이즈를 얹습니다.
/// 밝기 혼합은 뒤 내용의 색상과 채도는 살리고 밝기만 `tint` 쪽으로 끌어와서, 배경이 무엇이든 글자 대비가 거의 같게 유지됩니다.
final class AcrylicView: NSView {
    private static let noiseOpacity: Float = 0.02
    private static let noiseSize = 128

    private let tint: ThemedColor
    private let luminosity = LayerView()
    private let noise = LayerView()

    init(tint: ThemedColor) {
        self.tint = tint
        super.init(frame: .zero)

        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        luminosity.layer?.compositingFilter = "luminosityBlendMode"
        noise.layer?.backgroundColor = Self.noisePattern
        noise.layer?.opacity = Self.noiseOpacity
        for view in [blur, luminosity, noise] {
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTint()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyTint()
    }

    private func applyTint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            luminosity.layer?.backgroundColor = Theme.color(tint).cgColor
        }
    }

    /// 회색조 무작위 점으로 만든 바둑판 무늬 색입니다.
    private static let noisePattern: CGColor = {
        var generator = SystemRandomNumberGenerator()
        var pixels = [UInt8](repeating: 0, count: noiseSize * noiseSize)
        for index in pixels.indices { pixels[index] = UInt8.random(in: 0...255, using: &generator) }
        let image = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(
                data: buffer.baseAddress, width: noiseSize, height: noiseSize, bitsPerComponent: 8,
                bytesPerRow: noiseSize, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )?.makeImage()
        }
        guard let image else { return NSColor.clear.cgColor }
        return NSColor(patternImage: NSImage(cgImage: image, size: NSSize(width: noiseSize, height: noiseSize))).cgColor
    }()
}

/// 층 하나만 가진 뷰입니다.
private final class LayerView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// 반투명 배경 뷰를 재질에 맞게 만듭니다.
@MainActor
enum Surface {
    /// `material`이 Liquid Glass면 시스템 유리 효과를, Acrylic이면 `tint`를 쓴 `AcrylicView`를 돌려줍니다.
    static func make(_ material: BackgroundMaterial, tint: ThemedColor, cornerRadius: CGFloat = 0) -> NSView {
        switch material {
        case .acrylic:
            return AcrylicView(tint: tint)
        case .liquidGlass:
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = cornerRadius
            glass.tintColor = Theme.color(tint)
            return glass
        }
    }
}

/// SwiftUI에서 쓰는 반투명 배경입니다. 재질이 바뀌면 뷰를 새로 만들도록 부르는 쪽에서 `.id(material)`을 붙입니다.
struct SurfaceBackground: NSViewRepresentable {
    let material: BackgroundMaterial
    let tint: ThemedColor

    func makeNSView(context: Context) -> NSView { Surface.make(material, tint: tint) }
    func updateNSView(_ view: NSView, context: Context) {}
}
