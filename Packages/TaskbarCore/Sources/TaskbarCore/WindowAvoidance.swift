import CoreGraphics

/// 작업표시줄이 떠 있는 화면입니다. `visibleFrame`은 시스템이 알려 준 사용 가능 영역이고, `thickness`는 화면 아래 끝에서 잰 막대 높이입니다.
public struct ReservedScreen: Equatable, Sendable {
    public let id: UInt32
    public let frame: CGRect
    public let visibleFrame: CGRect
    public let thickness: Double

    public init(id: UInt32, frame: CGRect, visibleFrame: CGRect, thickness: Double) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.thickness = thickness
    }

    /// 창의 아래 변이 놓일 높이입니다. 막대와 시스템이 비워 둔 영역(독) 가운데 더 높은 쪽입니다.
    var bottomBoundary: Double {
        max(visibleFrame.minY, frame.minY + thickness)
    }
}

/// 아래 가장자리에 붙은 창이 작업표시줄을 피하도록 프레임을 계산한다. 프레임은 모두 AppKit 좌표다.
public enum WindowAvoidance {
    /// 창의 아래 변이 `visibleFrame`의 아래 변과 `tolerance` 안에서 맞고, 창 전체가 `visibleFrame` 안에 있으면 true다.
    public static func isSnappedToBottom(window: CGRect, visibleFrame: CGRect, tolerance: Double) -> Bool {
        abs(window.minY - visibleFrame.minY) <= tolerance
            && window.minX >= visibleFrame.minX - tolerance
            && window.maxX <= visibleFrame.maxX + tolerance
            && window.minY >= visibleFrame.minY - tolerance
            && window.maxY <= visibleFrame.maxY + tolerance
    }

    /// 창이 아래 가장자리에 붙어 있으면 아래 변을 `screen.bottomBoundary`까지 올린 프레임이다. 붙어 있지 않거나 올릴 필요가 없으면 nil이다.
    public static func adjustedFrame(window: CGRect, screen: ReservedScreen, tolerance: Double) -> CGRect? {
        guard isSnappedToBottom(window: window, visibleFrame: screen.visibleFrame, tolerance: tolerance),
              screen.bottomBoundary > screen.visibleFrame.minY else { return nil }
        let lift = screen.bottomBoundary - screen.visibleFrame.minY
        return CGRect(x: window.minX, y: window.minY + lift, width: window.width, height: window.height - lift)
    }
}

extension WindowAvoidance {
    /// `reconciledFrame`의 결과다. `frame`이 nil이면 창을 건드리지 않고, `fittedToCurrent`는 창이 현재 막대 높이에 맞춰졌으면 true다.
    public struct Reconciliation: Sendable, Equatable {
        public let frame: CGRect?
        public let fittedToCurrent: Bool
    }

    /// 창의 아래 변이 `previous`가 잡아 둔 경계(`previous.bottomBoundary`)에 `tolerance` 안에서 놓여 있으면,
    /// 그 변을 화면의 지금 사용 가능한 아래 변(`liveVisibleFrame`)까지 내린 프레임이다. 아니면 nil이다.
    public static func releasedFrame(
        window: CGRect, previous: ReservedScreen, liveVisibleFrame: CGRect, tolerance: Double
    ) -> CGRect? {
        let visible = previous.visibleFrame
        guard window.minX >= visible.minX - tolerance, window.maxX <= visible.maxX + tolerance,
              window.minY >= visible.minY - tolerance, window.maxY <= visible.maxY + tolerance,
              abs(window.minY - previous.bottomBoundary) <= tolerance,
              window.maxY > liveVisibleFrame.minY
        else { return nil }
        return CGRect(x: window.minX, y: liveVisibleFrame.minY,
                      width: window.width, height: window.maxY - liveVisibleFrame.minY)
    }

    /// 창이 `previous` 예약에 맞춰져 있었다면 먼저 그 변을 `liveVisibleFrame`의 아래 변까지 내리고, 그다음 `current` 예약을 적용한 프레임이다.
    /// `previous`와 `current`가 같으면 내리지 않는다. `previous`가 없거나 창이 그 경계에 있지 않으면 `current`만 적용한다.
    public static func reconciledFrame(
        window: CGRect, previous: ReservedScreen?, current: ReservedScreen?, liveVisibleFrame: CGRect, tolerance: Double
    ) -> Reconciliation {
        var base = window
        if let previous, previous != current,
           let released = releasedFrame(
               window: window, previous: previous, liveVisibleFrame: liveVisibleFrame, tolerance: tolerance) {
            base = released
        }
        if let current, let fitted = adjustedFrame(window: base, screen: current, tolerance: tolerance) {
            return Reconciliation(frame: fitted == window ? nil : fitted, fittedToCurrent: true)
        }
        return Reconciliation(frame: base == window ? nil : base, fittedToCurrent: false)
    }
}
