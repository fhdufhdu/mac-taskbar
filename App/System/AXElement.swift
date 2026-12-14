import ApplicationServices

/// 손쉬운 사용 창 요소의 `CGWindowID`를 읽는 비공개 함수입니다. 공개 API에는 같은 일을 하는 함수가 없습니다.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

/// 손쉬운 사용 요소를 감싼 얇은 래퍼다. 읽기와 쓰기는 요소마다 짧은 응답 제한을 두어 응답 없는 앱이 호출한 쪽을 오래 막지 못하게 한다.
struct AXElement: @unchecked Sendable {
    struct Failure: Error {
        let code: AXError
    }

    private static let messagingTimeout: Float = 0.25

    let raw: AXUIElement

    init(_ raw: AXUIElement) {
        self.raw = raw
        AXUIElementSetMessagingTimeout(raw, Self.messagingTimeout)
    }

    init(application pid: pid_t) {
        self.init(AXUIElementCreateApplication(pid))
    }

    /// 같은 요소는 호출 간에도 같은 값을 갖는다.
    var identity: CFHashCode { CFHash(raw) }

    /// 창 요소의 창 서버 번호(`CGWindowID`)다. 창이 아니거나 읽지 못하면 nil이다.
    var windowNumber: CGWindowID? {
        var number: CGWindowID = 0
        guard _AXUIElementGetWindow(raw, &number) == .success, number != 0 else { return nil }
        return number
    }

    func attribute<T>(_ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(raw, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    /// 속성 여러 개를 호출 한 번으로 읽은 결과다.
    struct Attributes {
        fileprivate let values: [String: AnyObject]

        /// 값이 없거나, 읽지 못했거나, 형식이 다르면 nil이다.
        func value<T>(_ name: String) -> T? {
            guard let value = values[name], error(name) == nil else { return nil }
            return value as? T
        }

        /// 문자열 속성의 읽기 결과다.
        func status(_ name: String) -> StringStatus {
            switch error(name) {
            case nil:
                guard let text = values[name] as? String, !text.isEmpty else { return .absent }
                return .value(text)
            case .noValue, .attributeUnsupported: return .absent
            default: return .failed
            }
        }

        func rect(_ name: String) -> CGRect? {
            var rect = CGRect.zero
            guard let value = axValue(name), AXValueGetValue(value, .cgRect, &rect) else { return nil }
            return rect
        }

        /// 창의 프레임(손쉬운 사용 좌표)이다. 위치나 크기를 읽지 못하면 nil이다.
        var frame: CGRect? {
            var origin = CGPoint.zero
            var size = CGSize.zero
            guard let position = axValue(kAXPositionAttribute), AXValueGetValue(position, .cgPoint, &origin),
                  let dimensions = axValue(kAXSizeAttribute), AXValueGetValue(dimensions, .cgSize, &size)
            else { return nil }
            return CGRect(origin: origin, size: size)
        }

        private func axValue(_ name: String) -> AXValue? {
            guard let value = values[name], CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
            return (value as! AXValue)
        }

        /// 읽지 못한 속성은 값 자리에 오류 코드를 담은 `AXValue`가 온다.
        private func error(_ name: String) -> AXError? {
            var error = AXError.success
            guard let value = axValue(name), AXValueGetValue(value, .axError, &error) else { return nil }
            return error
        }
    }

    /// 속성들을 대상 앱과 한 번만 통신해 읽는다. 응답 실패나 시간 초과면 nil이다.
    func attributes(_ names: [String]) -> Attributes? {
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(raw, names as CFArray, [], &result) == .success,
              let values = result as? [AnyObject], values.count == names.count
        else { return nil }
        return Attributes(values: Dictionary(zip(names, values)) { first, _ in first })
    }

    /// 문자열 속성의 읽기 결과다. 값이 없거나 비어 있으면 `absent`, 응답 실패나 시간 초과면 `failed`다.
    enum StringStatus {
        case value(String)
        case absent
        case failed
    }

    func status(_ name: String) -> StringStatus { attributes([name])?.status(name) ?? .failed }

    func setAttribute(_ name: String, _ value: CFTypeRef) throws {
        let error = AXUIElementSetAttributeValue(raw, name as CFString, value)
        if error != .success { throw Failure(code: error) }
    }

    func elements(_ name: String) -> [AXElement] {
        let children: [AXUIElement]? = attribute(name)
        return (children ?? []).map(AXElement.init)
    }

    /// 창의 프레임(손쉬운 사용 좌표)이다. 위치나 크기를 읽지 못하면 nil이다.
    var frame: CGRect? { attributes([kAXPositionAttribute, kAXSizeAttribute])?.frame }

    /// 창의 프레임(손쉬운 사용 좌표)을 위치, 크기, 위치 순서로 쓴다.
    /// 먼저 쓴 위치가 화면 가장자리에서 잘려도 크기를 쓴 뒤 위치를 다시 써서 최종 위치를 맞춘다.
    func setFrame(_ frame: CGRect) {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let dimensions = AXValueCreate(.cgSize, &size) else { return }
        try? setAttribute(kAXPositionAttribute, position)
        try? setAttribute(kAXSizeAttribute, dimensions)
        try? setAttribute(kAXPositionAttribute, position)
    }

    /// 요소를 값으로 갖는 속성의 읽기 결과다.
    func element(_ name: String) -> AXElement? {
        let value: AXUIElement? = attribute(name)
        return value.map(AXElement.init)
    }

    func perform(_ action: String) throws {
        let error = AXUIElementPerformAction(raw, action as CFString)
        if error != .success { throw Failure(code: error) }
    }
}

/// 앱 하나(pid)의 손쉬운 사용 알림을 메인 런루프로 받는다. 요소마다 알림을 더하거나 뺄 수 있다.
@MainActor
final class AXNotificationObserver {
    typealias Handler = @MainActor (_ element: AXElement, _ notification: String) -> Void

    /// 알림 등록과 해제는 어느 스레드에서 불러도 되므로 메인 액터 밖에서 읽는다. 만든 뒤에는 바뀌지 않는다.
    private nonisolated(unsafe) let observer: AXObserver
    private let handler: Handler
    private var isInvalidated = false

    init?(pid: pid_t, handler: @escaping Handler) {
        var created: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let target = Unmanaged<AXNotificationObserver>.fromOpaque(refcon).takeUnretainedValue()
            let wrapped = AXElement(element)
            let name = notification as String
            MainActor.assumeIsolated { target.handler(wrapped, name) }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return nil }
        observer = created
        self.handler = handler
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }

    /// 앱이 일시적으로 응답하지 못해 등록하지 못했으면 false를 돌려준다. 이미 등록했거나 앱이 지원하지 않는 알림은 true다.
    /// 대상 앱과 통신하므로 응답 없는 앱이 호출한 쪽을 막을 수 있다. 메인 액터 밖에서 부른다.
    @discardableResult
    nonisolated func add(_ notification: String, to element: AXElement) -> Bool {
        let error = AXObserverAddNotification(
            observer, element.raw, notification as CFString, Unmanaged.passUnretained(self).toOpaque())
        return error == .success || error == .notificationAlreadyRegistered || error == .notificationUnsupported
    }

    /// 요소에 알림을 메인 액터 밖에서 등록한다. 기다리지 않으며, 등록하지 못한 알림은 건너뛴다.
    func addInBackground(_ notifications: [String], to element: AXElement) {
        Task.detached {
            for notification in notifications { self.add(notification, to: element) }
        }
    }

    /// 알림 수신을 멈춘다. 이후에는 이 객체를 쓰지 않는다.
    func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    isolated deinit {
        invalidate()
    }
}
