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
    @State private var connectedScreens = NSScreen.screens

    private static let loginFailureMessage = "로그인 시 실행 설정을 바꾸지 못했습니다."

    var body: some View {
        Form {
            Section("독") {
                Toggle("독 숨기기", isOn: $store.settings.hideDock)
                LabeledContent {
                    Button("독 복원", action: restoreDock)
                } label: {
                    Text("독이 사라진 채 남았을 때 독을 되살립니다.")
                }
            }
            Section("작업표시줄") {
                Picker("모양", selection: $store.settings.appearance) {
                    Text("시스템").tag(AppearanceMode.system)
                    Text("라이트").tag(AppearanceMode.light)
                    Text("다크").tag(AppearanceMode.dark)
                }
                .pickerStyle(.segmented)
                Picker("우클릭 메뉴 모양", selection: $store.settings.menuAppearance) {
                    Text("작업표시줄과 같게").tag(FlyoutAppearance.taskbar)
                    Text("라이트").tag(FlyoutAppearance.light)
                    Text("다크").tag(FlyoutAppearance.dark)
                }
                Picker("미리보기 모양", selection: $store.settings.previewAppearance) {
                    Text("작업표시줄과 같게").tag(FlyoutAppearance.taskbar)
                    Text("라이트").tag(FlyoutAppearance.light)
                    Text("다크").tag(FlyoutAppearance.dark)
                }
                TaskbarBackgroundFields(title: "라이트 모드", isDark: false, settings: $store.settings)
                TaskbarBackgroundFields(title: "다크 모드", isDark: true, settings: $store.settings)
                Picker("버튼 정렬", selection: $store.settings.alignment) {
                    Text("왼쪽").tag(Alignment.leading)
                    Text("가운데").tag(Alignment.center)
                }
                Picker("작업표시줄 단추 합치기", selection: $store.settings.combineButtons) {
                    Text("항상").tag(CombineButtons.always)
                    Text("작업표시줄이 꽉 찼을 때").tag(CombineButtons.whenFull)
                    Text("안 함").tag(CombineButtons.never)
                }
                Picker("작은 단추", selection: $store.settings.smallButtons) {
                    Text("안 함").tag(SmallButtons.never)
                    Text("작업표시줄이 가득 찼을 때").tag(SmallButtons.whenFull)
                    Text("항상").tag(SmallButtons.always)
                }
                DelayField(title: "미리보기 표시 지연", value: $store.settings.previewDelayMs, isOwnWindow: isOwnWindow)
                DelayField(title: "미리보기 닫힘 지연", value: $store.settings.previewCloseDelayMs, isOwnWindow: isOwnWindow)
                Toggle("호버 단축키(Q·W) 사용", isOn: $store.settings.hoverKeysEnabled)
                Toggle("자기 화면에 있는 창만 표시", isOn: $store.settings.showOnlyOwnScreenWindows)
                Toggle(isOn: $store.settings.captureWindowsInBackground) {
                    Text("백그라운드에서 창 캡처")
                    Text("미리보기를 띄우지 않은 동안에도 맨 앞 창을 캡처해 두어, 미리보기를 띄운 적 없이 최소화한 창도 썸네일이 보입니다. 끄면 보라색 화면 녹화 표시기가 뜨지 않고 DRM 영상의 깜빡임이 줄어드는 대신, 그런 창은 썸네일이 비어 보일 수 있습니다.")
                }
            }
            Section("고양이") {
                Toggle("작업표시줄 고양이", isOn: $store.settings.catsEnabled)
                Stepper(
                    "고양이 \(store.settings.catCount)마리",
                    value: $store.settings.catCount,
                    in: TaskbarSettings.catCountRange
                )
                .disabled(!store.settings.catsEnabled)
                catDisplayList
            }
            Section("다른 앱") {
                Toggle(isOn: $store.settings.rectangleGap) {
                    Text("Rectangle과 겹치지 않게 하기")
                    Text("Rectangle이 창을 작업표시줄 위까지만 놓도록 Rectangle의 아래쪽 화면 간격을 작업표시줄 높이로 맞춥니다. 값이 바뀌면 Rectangle을 다시 실행합니다. 끄면 간격을 0으로 되돌립니다.")
                }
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
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            connectedScreens = NSScreen.screens
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            if isOwnWindow(notification) { refresh() }
        }
    }

    /// 연결된 화면마다 고양이를 보일지 고르는 토글입니다. 실제로 고양이가 나오는 화면이 켜진 상태로 보이고,
    /// 켜진 화면이 하나뿐이면 그 토글은 끌 수 없습니다.
    private var catDisplayList: some View {
        let targets = CatDisplays.targets(connectedScreens, selected: store.settings.catDisplays)
            .compactMap(\.displayUUID)
        let screens = connectedScreens.compactMap { screen in screen.displayUUID.map { (uuid: $0, name: screen.localizedName) } }
        return LabeledContent("고양이가 나올 화면") {
            VStack(alignment: .leading) {
                ForEach(screens, id: \.uuid) { screen in
                    let isOn = targets.contains(screen.uuid)
                    let isLast = isOn && targets.count == 1
                    Toggle(screen.name, isOn: Binding(
                        get: { isOn },
                        set: { setCatDisplay(screen.uuid, on: $0, targets: targets) }))
                    .disabled(isLast)
                    .accessibilityHint(isLast ? "고양이가 나오는 화면이 하나뿐이라 끌 수 없습니다."
                                              : "이 화면의 작업표시줄에 고양이를 보입니다.")
                }
            }
        }
        .disabled(!store.settings.catsEnabled)
    }

    /// 연결되지 않은 화면의 선택은 남기고, 연결된 화면은 지금 고양이가 나오는 화면에 `uuid`를 더하거나 뺍니다.
    private func setCatDisplay(_ uuid: String, on: Bool, targets: [String]) {
        let connected = Set(connectedScreens.compactMap(\.displayUUID))
        var selected = store.settings.catDisplays.filter { !connected.contains($0) } + targets.filter { $0 != uuid }
        if on { selected.append(uuid) }
        store.settings.catDisplays = selected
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

/// 밀리초 정수 입력 칸입니다. 입력은 숫자만 받고, Return·포커스 이동·설정 창 닫힘 때 0~2000으로 맞춰 저장합니다.
/// 한 모드(라이트·다크)의 작업표시줄 배경 색상 입력입니다.
private struct TaskbarBackgroundFields: View {
    let title: String
    let isDark: Bool
    @Binding var settings: TaskbarSettings

    /// 창 제목 글자가 읽히도록 지킬 최소 대비율(WCAG 2.2 AA 일반 글자)입니다.
    private static let minContrast = 4.5

    private var hex: Binding<String?> {
        isDark ? $settings.taskbarColorDark : $settings.taskbarColorLight
    }

    private func pick(_ color: ThemedColor) -> RGBA { isDark ? color.dark : color.light }

    private var solid: RGBA { pick(settings.taskbarColor(DesignTokens.taskbarBgSolid)) }

    private var color: Binding<Color> {
        Binding(
            get: { Color(nsColor: Theme.nsColor(solid)) },
            set: { newValue in
                guard let srgb = NSColor(newValue).usingColorSpace(.sRGB) else { return }
                hex.wrappedValue = RGBA(
                    r: srgb.redComponent, g: srgb.greenComponent, b: srgb.blueComponent, a: 1
                ).hex
            })
    }

    var body: some View {
        LabeledContent("\(title) 색상") {
            HStack {
                ColorPicker("\(title) 색상", selection: color, supportsOpacity: false)
                    .labelsHidden()
                Button("기본값") { hex.wrappedValue = nil }
                    .disabled(hex.wrappedValue == nil)
                    .accessibilityLabel("\(title) 색상 기본값으로 되돌리기")
            }
        }
        if RGBA.contrastRatio(solid, pick(DesignTokens.textPrimary)) < Self.minContrast {
            Text("이 색에서는 작업표시줄의 창 제목 글자가 잘 보이지 않을 수 있습니다.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DelayField: View {
    let title: String
    @Binding var value: Int
    let isOwnWindow: (Notification) -> Bool

    @State private var text = ""
    @FocusState private var focused: Bool

    /// 입력한 숫자가 지금 값과 다를 때만 저장하고, 칸에도 맞춘 값을 보여 줍니다. Int 범위를 넘는 숫자는 상한으로 봅니다.
    private func commit() {
        if !text.isEmpty {
            let entered = Int(text) ?? TaskbarSettings.previewDelayRange.upperBound
            if entered != value { value = entered }
        }
        text = String(value)
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                TextField(title, text: $text)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: text) { _, newText in
                        let digits = newText.filter(\.isASCII).filter(\.isNumber)
                        if digits != newText { text = digits }
                    }
                    .onChange(of: focused) { _, isFocused in
                        if !isFocused { commit() }
                    }
                    .accessibilityLabel(title)
                    .accessibilityHint("밀리초, 0에서 2000")
                Text("ms")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        } label: {
            Text(title)
                .accessibilityHidden(true)
        }
        .onAppear { text = String(value) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            if isOwnWindow(notification) { commit() }
        }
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

    /// 창이 없으면 만들고, 있으면 앞으로 가져옵니다. 앱 활성화가 받아들여지지 않아도 창은 다른 앱 창 위로 올립니다.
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
        window?.orderFrontRegardless()
    }
}
