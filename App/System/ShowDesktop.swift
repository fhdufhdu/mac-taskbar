import CoreFoundation

@_silgen_name("CoreDockSendNotification")
private func CoreDockSendNotification(_ notification: CFString, _ unused: Int32) -> Int32

/// macOS의 "데스크탑 보기"를 켜고 끕니다. 켜면 모든 창이 화면 가장자리로 비켜나고, 다시 부르면 제자리로 돌아옵니다.
/// 작업표시줄 패널은 `.stationary`라 함께 비켜나지 않습니다.
enum ShowDesktop {
    static func toggle() {
        _ = CoreDockSendNotification("com.apple.showdesktop.awake" as CFString, 0)
    }
}
