import AppKit
import SwiftUI
import TaskbarCore

/// 설정 창 본문이다. 설정 값은 `SettingsStore`에 곧바로 저장되어 작업표시줄에 반영된다.
struct SettingsView: View {
    @Bindable var store: SettingsStore
    let restoreDock: () -> Void
    let isOwnWindow: (Notification) -> Bool

    @State private var accessibilityGranted = AccessibilityPermission.isGranted
    @State private var screenRecordingGranted = ScreenRecordingPermission.isGranted
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchAtLoginFailed = false
    @State private var loginToggleID = 0
    @State private var delayText = ""
    @FocusState private var delayFocused: Bool

    private static let loginFailureMessage = "로그인 시 실행 설정을 바꾸지 못했습니다."

    /// 입력한 숫자를 0~2000으로 맞춰 저장하고, 칸에도 맞춘 값을 보여 줍니다. Int 범위를 넘는 숫자는 2000으로 봅니다.
    private func commitDelay() {
        if !delayText.isEmpty {
            store.settings.previewDelayMs = Int(delayText) ?? TaskbarSettings.previewDelayRange.upperBound
        }
        delayText = String(store.settings.previewDelayMs)
    }

    var body: some View {
        Form {
            Section("독") {
                Toggle("독 숨기기", isOn: $store.settings.hideDock)
                LabeledContent {
                    Button("독 복원", action: restoreDock)
                } label: {
                    Text("독이 사라진 채 남았을 때 누르세요.")
                }
            }
            Section("작업표시줄") {
                Picker("버튼 정렬", selection: $store.settings.alignment) {
                    Text("왼쪽").tag(Alignment.leading)
                    Text("가운데").tag(Alignment.center)
                }
                Toggle("창 제목 표시", isOn: $store.settings.showLabels)
                Picker("작은 단추", selection: $store.settings.smallButtons) {
                    Text("안 함").tag(SmallButtons.never)
                    Text("작업표시줄이 가득 찼을 때").tag(SmallButtons.whenFull)
                    Text("항상").tag(SmallButtons.always)
                }
                LabeledContent {
                    HStack(spacing: 4) {
                        TextField("미리보기 표시 지연", text: $delayText)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 64)
                            .focused($delayFocused)
                            .onSubmit(commitDelay)
                            .onChange(of: delayText) { _, text in
                                let digits = text.filter(\.isASCII).filter(\.isNumber)
                                if digits != text { delayText = digits }
                            }
                            .onChange(of: delayFocused) { _, focused in
                                if !focused { commitDelay() }
                            }
                            .accessibilityLabel("미리보기 표시 지연")
                            .accessibilityHint("밀리초, 0에서 2000")
                        Text("ms")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                } label: {
                    Text("미리보기 표시 지연")
                        .accessibilityHidden(true)
                }
                Toggle("자기 화면에 있는 창만 표시", isOn: $store.settings.showOnlyOwnScreenWindows)
            }
            Section("권한") {
                permissionRow(title: "손쉬운 사용", granted: accessibilityGranted) {
                    AccessibilityPermission.openSettings()
                }
                permissionRow(title: "화면 기록", granted: screenRecordingGranted) {
                    ScreenRecordingPermission.openSettings()
                }
                Text("허용한 뒤에는 앱을 다시 실행해야 적용될 수 있습니다.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("일반") {
                Toggle("로그인 시 실행", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        let succeeded = LaunchAtLogin.set(newValue)
                        launchAtLogin = LaunchAtLogin.isEnabled
                        launchAtLoginFailed = !succeeded
                        if !succeeded {
                            loginToggleID += 1
                            AccessibilityNotification.Announcement(Self.loginFailureMessage).post()
                        }
                    }
                ))
                .id(loginToggleID)
                if launchAtLoginFailed {
                    Label {
                        Text(Self.loginFailureMessage)
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                    .font(.callout)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, idealWidth: 460, minHeight: 360, idealHeight: 640)
        .onAppear {
            refresh()
            delayText = String(store.settings.previewDelayMs)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            if isOwnWindow(notification) { refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            if isOwnWindow(notification) { commitDelay() }
        }
    }

    private func permissionRow(title: String, granted: Bool, open: @escaping () -> Void) -> some View {
        LabeledContent {
            HStack {
                Text(granted ? "허용됨" : "허용 안 됨")
                    .foregroundStyle(.secondary)
                Button("열기", action: open)
                    .accessibilityLabel("\(title) 권한 열기")
            }
        } label: {
            Text(title)
        }
        .accessibilityElement(children: .contain)
    }

    private func refresh() {
        accessibilityGranted = AccessibilityPermission.isGranted
        screenRecordingGranted = ScreenRecordingPermission.isGranted
        launchAtLogin = LaunchAtLogin.isEnabled
        launchAtLoginFailed = false
    }
}

/// 설정 창을 하나만 만들어 보여준다.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let store: SettingsStore
    private let restoreDock: () -> Void

    init(store: SettingsStore, restoreDock: @escaping () -> Void) {
        self.store = store
        self.restoreDock = restoreDock
    }

    /// 창이 없으면 만들고, 있으면 앞으로 가져옵니다.
    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(store: store, restoreDock: restoreDock) { [weak self] notification in
                (notification.object as? NSWindow) === self?.window
            })
            let created = NSWindow(contentViewController: hosting)
            created.title = "작업표시줄 설정"
            created.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            created.isReleasedWhenClosed = false
            created.contentMinSize = NSSize(width: 460, height: 360)
            created.center()
            window = created
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
