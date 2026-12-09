import CoreGraphics

/// AppKit 좌표(주 화면 왼쪽 아래가 원점, y가 위로 증가)와 CG·손쉬운 사용 좌표(주 화면 왼쪽 위가 원점, y가 아래로 증가) 사이의 변환이다.
public enum ScreenCoordinates {
    /// 두 좌표계 중 한쪽의 프레임을 다른 쪽으로 바꾼다. 두 방향의 변환식이 같다.
    public static func flipped(_ frame: CGRect, primaryScreenHeight: Double) -> CGRect {
        CGRect(x: frame.minX, y: primaryScreenHeight - frame.minY - frame.height, width: frame.width, height: frame.height)
    }
}
