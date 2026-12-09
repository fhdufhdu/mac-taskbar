import SwiftUI
import TaskbarCore

/// 눌림 상태를 알려 주는 단추 모양입니다. 모양은 호출한 쪽이 그립니다.
struct PressReportingStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in isPressed = pressed }
    }
}

extension View {
    /// 키보드로 고른 항목에 바깥 2pt `focus-outer`, 안쪽 1pt `focus-inner` 포커스 링을 그립니다.
    func flyoutFocusRing(_ isOn: Bool, radius: CGFloat) -> some View {
        overlay {
            if isOn {
                ZStack {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(Theme.swiftUIColor(DesignTokens.focusOuter), lineWidth: 2)
                    RoundedRectangle(cornerRadius: max(radius - 2, 0))
                        .strokeBorder(Theme.swiftUIColor(DesignTokens.focusInner), lineWidth: 1)
                        .padding(2)
                }
                .allowsHitTesting(false)
            }
        }
    }
}
