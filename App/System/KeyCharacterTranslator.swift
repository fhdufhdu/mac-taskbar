import Carbon
import Foundation

/// 키 코드가 현재 영문(ASCII) 자판 배열에서 수식키 없이 만드는 글자를 알려 줍니다.
/// 한글·일본어·중국어 같은 입력기를 쓰는 중에도 그 아래 영문 배열을 쓰고, AZERTY·Dvorak 같은 배열을 따릅니다.
/// 입력 소스가 바뀌면 캐시를 비웁니다. 메인 스레드에서만 부릅니다.
@MainActor
final class KeyCharacterTranslator {
    static let shared = KeyCharacterTranslator()

    private var cache: [UInt16: Character?] = [:]
    private var observer: (any NSObjectProtocol)?

    private init() {
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cache = [:] }
        }
    }

    func character(forKeyCode keyCode: UInt16) -> Character? {
        if let cached = cache[keyCode] { return cached }
        let translated = Self.translate(keyCode)
        cache[keyCode] = translated
        return translated
    }

    private static func translate(_ keyCode: UInt16) -> Character? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(layoutData) else { return nil }
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            UCKeyTranslate(
                layout, keyCode, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length).first
    }
}
