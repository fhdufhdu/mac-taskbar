import CoreGraphics

/// 플라이아웃(툴팁, 미리보기, 메뉴)이 놓일 자리를 계산합니다. 좌표는 모두 AppKit 화면 좌표(y가 위로 증가)입니다.
public enum FlyoutPlacement {
    public static let defaultMargin: CGFloat = 8

    /// 아래 끝이 `barTop + gap`, 가로 가운데가 `anchor.midX`인 프레임을 돌려줍니다.
    /// 화면 좌우 `margin` 안쪽으로 밀어 넣으며, 화면보다 넓으면 왼쪽을 맞춥니다.
    public static func frame(
        size: CGSize, anchor: CGRect, barTop: CGFloat, screenFrame: CGRect, gap: CGFloat = 8, margin: CGFloat = defaultMargin
    ) -> CGRect {
        let centered = anchor.midX - size.width / 2
        let x = max(screenFrame.minX + margin, min(centered, screenFrame.maxX - margin - size.width))
        return CGRect(x: x, y: barTop + gap, width: size.width, height: size.height)
    }
}
