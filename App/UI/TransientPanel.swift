import AppKit

/// 플라이아웃을 담는 테두리 없는 패널입니다. 앱을 활성화하지 않으며, `canBecomeKey`가 true일 때만 키 창이 됩니다.
/// 그림자는 내용 뷰가 직접 그리므로 창 그림자는 쓰지 않습니다. Esc는 `onCancel`로 보냅니다.
final class TransientPanel: NSPanel {
    var onCancel: (() -> Void)?
    private let becomesKey: Bool

    init(contentView: NSView, canBecomeKey: Bool) {
        becomesKey = canBecomeKey
        super.init(
            contentRect: CGRect(origin: .zero, size: contentView.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { becomesKey }
    override var canBecomeMain: Bool { false }

    /// 플라이아웃 그림자 여백이 화면 가장자리 밖으로 나가도 위치를 그대로 둡니다.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
