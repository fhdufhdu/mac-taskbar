import AppKit
import SwiftUI
import TaskbarCore

/// WinUI Acrylic 브러시의 색 덮개(TintOpacity) 불투명도입니다. 밝기 혼합 층 불투명도(TintLuminosityOpacity)는 `tint` 색의 알파가 정합니다.
struct AcrylicRecipe {
    let tintLight: CGFloat
    let tintDark: CGFloat

    /// 작업표시줄처럼 화면 가장자리에 붙는 표면입니다(AcrylicBackgroundFillColorBase).
    static let base = AcrylicRecipe(tintLight: 0, tintDark: 0.5)
    /// 메뉴·미리보기·툴팁처럼 잠깐 뜨는 표면입니다(AcrylicBackgroundFillColorDefault).
    static let standard = AcrylicRecipe(tintLight: 0, tintDark: 0.15)
}

/// Fluent Acrylic 배경입니다. 층 순서는 흐림, 밝기 혼합, 색 덮개, 노이즈입니다.
/// - 흐림: 창 뒤 화면을 반경 30으로 흐립니다(`BackdropBlurView`). 뒤 내용의 밝기와 색을 바꾸지 않아 어두운 배경 위에서는 표면도 어두워집니다.
/// - 밝기 혼합: `tint` 색을 `tint`의 알파만큼 덮어, 뒤 내용의 색상과 채도는 살리고 밝기만 `tint` 쪽으로 끌어옵니다.
///   배경이 무엇이든 글자 대비가 거의 같게 유지됩니다.
/// - 색 덮개: 같은 색을 `recipe`의 색 덮개 불투명도만큼 보통 혼합으로 덮어 색을 입힙니다.
/// - 노이즈: 2% 회색조 노이즈로 흐린 면의 띠를 감춥니다.
final class AcrylicView: NSView {
    private static let noiseOpacity: Float = 0.02
    private static let noiseSize = 128

    private let tint: ThemedColor
    private let recipe: AcrylicRecipe
    private let luminosity = LayerView()
    private let color = LayerView()
    private let noise = LayerView()

    init(tint: ThemedColor, recipe: AcrylicRecipe) {
        self.tint = tint
        self.recipe = recipe
        super.init(frame: .zero)

        let blur = BackdropBlurView.make()
        luminosity.layer?.compositingFilter = "luminosityBlendMode"
        noise.layer?.backgroundColor = Self.noisePattern
        noise.layer?.opacity = Self.noiseOpacity
        for view in [blur, luminosity, color, noise] {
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
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let cgColor = Theme.color(tint).cgColor
            luminosity.layer?.backgroundColor = cgColor
            color.layer?.backgroundColor = cgColor.copy(alpha: 1)
        }
        color.layer?.opacity = Float(isDark ? recipe.tintDark : recipe.tintLight)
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

/// 창 뒤 화면을 그대로 흐리는 뷰입니다. Core Animation의 `CABackdropLayer`에 가우시안 흐림 필터를 겁니다.
/// 가장자리 보정(`inputNormalizeEdges`)을 켜서 표면 가장자리까지 고르게 흐립니다.
/// `CABackdropLayer`나 `CAFilter`를 찾지 못하면 `popover` 재질의 `NSVisualEffectView`를 돌려줍니다.
/// `CABackdropLayer`·`CAFilter`는 비공개 API라 macOS 업데이트로 사라질 수 있고, App Store 심사에서 거절될 수 있습니다.
private enum BackdropBlurView {
    private static let blurRadius = 30

    static func make() -> NSView {
        guard let layerClass = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              let blur = filter("gaussianBlur") else { return fallback() }
        blur.setValue(blurRadius, forKey: "inputRadius")
        blur.setValue(true, forKey: "inputNormalizeEdges")
        let backdrop = layerClass.init()
        backdrop.setValue(true, forKey: "windowServerAware")
        backdrop.filters = [blur]
        let view = NSView()
        view.layer = backdrop
        view.wantsLayer = true
        return view
    }

    private static func filter(_ type: String) -> NSObject? {
        guard let filterClass: AnyClass = NSClassFromString("CAFilter") else { return nil }
        let selector = NSSelectorFromString("filterWithType:")
        guard (filterClass as AnyObject).responds(to: selector) else { return nil }
        return (filterClass as AnyObject).perform(selector, with: type)?.takeUnretainedValue() as? NSObject
    }

    private static func fallback() -> NSView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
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

/// SwiftUI에서 쓰는 Acrylic 배경입니다. 색이 바뀌면 뷰를 새로 만들도록 부르는 쪽에서 `.id`를 붙입니다.
struct AcrylicBackground: NSViewRepresentable {
    let tint: ThemedColor
    let recipe: AcrylicRecipe

    func makeNSView(context: Context) -> NSView { AcrylicView(tint: tint, recipe: recipe) }
    func updateNSView(_ view: NSView, context: Context) {}
}
