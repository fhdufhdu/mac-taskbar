import CoreGraphics
import OSLog
import TaskbarCore

/// 포인터가 앱 버튼이나 미리보기 카드 위에 있는 동안에만 켜지는 키 입력 탭입니다.
/// 켜져 있는 동안 영문 자판 배열에서 q·w를 만드는 수식키 없는 키만 삼키고 나머지 키는 그대로 지나가게 합니다. 손쉬운 사용 권한이 필요합니다.
@MainActor
final class HoverKeyTap {
    static let shared = HoverKeyTap()

    /// 포인터가 올라간 곳과 그곳에서 할 일입니다. `owner`로 같은 곳의 올림·벗어남을 짝짓습니다.
    struct Target {
        let owner: String
        let kind: HoverKeyTarget
        let perform: @MainActor (HoverKeyAction) -> Void
    }

    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "hover-keys")
    private static let modifierMask: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]

    private var target: Target?
    private var tap: CFMachPort?
    private var didLogFailure = false

    /// 포인터가 `target` 위에 올라왔을 때 부릅니다. 탭을 켭니다.
    func enter(_ target: Target) {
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

    /// 키 하나를 처리합니다. 삼켜야 하면 true를 돌려줍니다. 탭 콜백과 같은 경로입니다.
    func dispatch(keyCode: UInt16, flags: CGEventFlags, isRepeat: Bool) -> Bool {
        let decision = HoverKeys.decide(
            target: target?.kind, character: KeyCharacterTranslator.shared.character(forKeyCode: keyCode), hasModifiers: !flags.isDisjoint(with: Self.modifierMask), isRepeat: isRepeat)
        switch decision {
        case .passThrough:
            return false
        case .ignore:
            return true
        case .perform(let action):
            target?.perform(action)
            return true
        }
    }

    private func setEnabled(_ enabled: Bool) {
        if enabled, tap == nil { tap = makeTap() }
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
            if !didLogFailure {
                didLogFailure = true
                Self.logger.error("hover key tap could not be created (accessibility permission?)")
            }
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, created, 0), .commonModes)
        CGEvent.tapEnable(tap: created, enable: false)
        return created
    }
}
