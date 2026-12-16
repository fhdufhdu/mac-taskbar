import AppKit
import CoreGraphics
import OSLog
import TaskbarCore

/// 포인터가 앱 버튼이나 미리보기 카드 위에 있는 동안에만 켜지는 키 입력 탭입니다.
/// 켜져 있는 동안 영문 자판 배열에서 q·w를 만드는 수식키 없는 키만 삼키고 나머지 키는 그대로 지나가게 합니다. 손쉬운 사용 권한이 필요합니다.
@MainActor
final class HoverKeyTap {
    static let shared = HoverKeyTap()

    /// 포인터가 올라간 곳과 그곳에서 할 일입니다. `owner`로 같은 곳의 올림·벗어남을 짝짓고,
    /// `rect`(AppKit 화면 좌표)를 포인터가 벗어났는데 벗어남 알림을 놓친 경우의 안전장치로 씁니다.
    /// `itemID`는 앱 버튼 대상일 때 그 버튼의 id이고, `appID`는 그 버튼이 속한 앱 버튼의 id이며, `displayID`는 그 버튼이 있는 화면입니다.
    struct Target {
        let owner: String
        let kind: HoverKeyTarget
        let rect: CGRect
        var itemID: String?
        var appID: String?
        var displayID: CGDirectDisplayID?
        let perform: @MainActor (HoverKeyAction) -> Void
    }

    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "hover-keys")
    private static let modifierMask: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]

    private var target: Target?
    private var tap: CFMachPort?
    /// 탭을 만들지 못했을 때의 손쉬운 사용 권한 상태입니다. 권한 상태가 바뀔 때까지 다시 만들지 않습니다.
    private var failedWithTrust: Bool?

    /// 호버 단축키를 쓰는지 여부입니다. 끄면 대상을 비우고 `enter`가 아무 일도 하지 않습니다.
    var isAllowed = true {
        didSet { if !isAllowed { clear() } }
    }

    /// 포인터가 `target` 위에 올라왔을 때 부릅니다. 탭을 켭니다.
    func enter(_ target: Target) {
        guard isAllowed else { return }
        self.target = target
        setEnabled(true)
    }

    /// 포인터가 `owner`를 벗어났을 때 부릅니다. 지금 대상이 `owner`일 때만 탭을 끕니다.
    func leave(owner: String) {
        guard target?.owner == owner else { return }
        clear()
    }

    /// 대상이 `kind`이면 비우고 탭을 끕니다.
    func clear(kind: HoverKeyTarget) {
        if target?.kind == kind { clear() }
    }

    func clear() {
        target = nil
        setEnabled(false)
    }

    /// 대상이 앱 버튼이고 그 버튼이 속한 앱이 `runningIDs`에 없으면(사라졌거나 실행 중이 아님) 비웁니다.
    func clearButtonTarget(unlessRunning runningIDs: Set<String>) {
        guard let target, target.kind == .appButton, let appID = target.appID, !runningIDs.contains(appID) else { return }
        clear()
    }

    /// 대상이 `displayID` 화면의 앱 버튼이면 그 버튼의 id입니다.
    func buttonTargetItemID(on displayID: CGDirectDisplayID) -> String? {
        target?.kind == .appButton && target?.displayID == displayID ? target?.itemID : nil
    }

    /// 대상이 `itemID` 버튼이면 비웁니다. 그 버튼이 목록에서 사라졌을 때 씁니다.
    func clearButtonTarget(itemID: String) {
        guard let target, target.kind == .appButton, target.itemID == itemID else { return }
        clear()
    }

    /// 대상이 `itemID` 버튼이고 그 버튼의 영역이 `anchor`와 다르면(버튼이 옮겨졌음) 비웁니다.
    func clearButtonTarget(itemID: String, unlessAnchor anchor: CGRect) {
        guard let target, target.kind == .appButton, target.itemID == itemID, target.rect != anchor else { return }
        clear()
    }

    /// 포인터 아래의 가장 위 창이 이 앱의 패널(작업표시줄·플라이아웃)인지 알려 줍니다.
    private static var pointerIsOverOwnPanel: Bool {
        let number = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
        return NSApp.window(withWindowNumber: number) is NSPanel
    }

    /// 키 하나를 처리합니다. 삼켜야 하면 true를 돌려줍니다. 탭 콜백과 같은 경로입니다.
    /// 포인터가 대상 영역 밖이거나 포인터 아래의 가장 위 창이 이 앱의 패널이 아니면 대상을 비우고 키를 넘깁니다. 우클릭 메뉴가 열려 있는 동안 앱 버튼 대상은 키를 받지 않습니다.
    /// 종료·창 닫기를 실행한 뒤에는 대상을 비웁니다.
    func dispatch(keyCode: UInt16, flags: CGEventFlags, isRepeat: Bool) -> Bool {
        guard let target else { return false }
        if target.kind == .appButton, FlyoutController.shared.menuOwner != nil { return false }
        let decision = HoverKeys.decide(
            target: target.kind, pointerInside: target.rect.contains(NSEvent.mouseLocation) && Self.pointerIsOverOwnPanel,
            character: KeyCharacterTranslator.shared.character(forKeyCode: keyCode),
            hasModifiers: !flags.isDisjoint(with: Self.modifierMask), isRepeat: isRepeat)
        switch decision {
        case .passThrough:
            return false
        case .ignore:
            return true
        case .expire:
            clear()
            return false
        case .perform(let action):
            target.perform(action)
            clear()
            return true
        }
    }

    private func setEnabled(_ enabled: Bool) {
        if enabled, tap == nil {
            if let failedWithTrust, failedWithTrust == AccessibilityPermission.isGranted { return }
            tap = makeTap()
            failedWithTrust = tap == nil ? AccessibilityPermission.isGranted : nil
        }
        guard let tap else { return }
        if CGEvent.tapIsEnabled(tap: tap) != enabled {
            CGEvent.tapEnable(tap: tap, enable: enabled)
            Self.logger.info("hover key tap \(enabled ? "enabled" : "disabled", privacy: .public)")
        }
    }

    /// 탭이 시간 초과나 사용자 입력으로 꺼졌을 때 부릅니다. 아직 대상 위에 있을 때만 다시 켭니다.
    fileprivate func tapWasDisabled() {
        Self.logger.info("hover key tap disabled by system")
        guard target != nil, let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: true)
        Self.logger.info("hover key tap re-enabled while hovering")
    }

    private func makeTap() -> CFMachPort? {
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let owner = Unmanaged<HoverKeyTap>.fromOpaque(refcon).takeUnretainedValue()
            let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let consumed = MainActor.assumeIsolated {
                switch type {
                case .tapDisabledByTimeout, .tapDisabledByUserInput:
                    owner.tapWasDisabled()
                    return false
                case .keyDown:
                    return owner.dispatch(keyCode: keyCode, flags: flags, isRepeat: isRepeat)
                default:
                    return false
                }
            }
            return consumed ? nil : Unmanaged.passUnretained(event)
        }
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.logger.error("hover key tap could not be created (accessibility permission?)")
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, created, 0), .commonModes)
        CGEvent.tapEnable(tap: created, enable: false)
        return created
    }
}
