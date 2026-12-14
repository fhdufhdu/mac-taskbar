import SwiftUI
import TaskbarCore

/// 주의를 요청한 앱 버튼의 채움입니다. Windows처럼 투명과 빨강 사이를 되풀이합니다.
/// 되풀이는 Core Animation이 앱 밖(렌더 서버)에서 그려, 깜빡이는 동안 앱이 프레임마다 다시 그리지 않습니다.
struct AttentionFillView: NSViewRepresentable {
    /// false면 깜빡이지 않고 짙은 채로 둡니다.
    let flashes: Bool

    func makeNSView(context: Context) -> FillView { FillView() }

    func updateNSView(_ view: FillView, context: Context) {
        view.flashes = flashes
    }

    final class FillView: NSView {
        private static let animationID = "attention"

        var flashes = false {
            didSet { updateAnimation() }
        }

        override var wantsUpdateLayer: Bool { true }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.cornerRadius = TaskbarMetrics.cardFillRadius
            layer?.cornerCurve = .continuous
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func updateLayer() {
            layer?.backgroundColor = Theme.color(DesignTokens.attentionBg).cgColor
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        /// 창에서 빠진 레이어는 애니메이션을 잃으므로 창에 들어올 때 다시 넣습니다.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateAnimation()
        }

        private func updateAnimation() {
            guard let layer else { return }
            guard flashes, window != nil else {
                layer.removeAnimation(forKey: Self.animationID)
                return
            }
            if layer.animation(forKey: Self.animationID) == nil {
                layer.add(Self.flashing(), forKey: Self.animationID)
            }
        }

        /// 짙어지기, 유지, 옅어지기, 쉬기를 한 주기로 끝없이 되풀이합니다.
        private static func flashing() -> CAAnimation {
            let rise = TaskbarMetrics.attentionRise
            let hold = rise + TaskbarMetrics.attentionHold
            let fall = hold + TaskbarMetrics.attentionFall
            let cycle = fall + TaskbarMetrics.attentionRest
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [0, 1, 1, 0, 0]
            animation.keyTimes = [0, rise, hold, fall, cycle].map { NSNumber(value: $0 / cycle) }
            animation.timingFunctions = [.easeOut, .linear, .easeIn, .linear].map(CAMediaTimingFunction.init(name:))
            animation.duration = cycle
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            return animation
        }
    }
}
