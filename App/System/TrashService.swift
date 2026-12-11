import AppKit
import CoreServices
import Observation
import OSLog
import os

/// Finder에게 물어 읽은 휴지통 상태입니다.
enum TrashStatus: Equatable, Sendable {
    case empty
    /// 항목이 `count`개 있습니다.
    case full(count: Int)
    /// 읽지 못했습니다. 휴지통에 항목이 있는지 알 수 없습니다.
    case unreadable
    /// 자동화 권한이 없어 읽지 못했습니다(-1743).
    case denied
}

/// 휴지통 상태를 읽고, 열기·비우기·파일 버리기를 합니다. 자동화 권한이 없으면 읽기를 멈춥니다.
/// 홈 휴지통 폴더가 바뀌거나 볼륨이 연결·해제되면 다시 읽고, 놓친 변화(다른 볼륨의 휴지통 등)에 대비해 60초마다도 읽습니다.
/// 휴지통 폴더를 감시하지 못하면 5초마다 읽습니다.
@MainActor @Observable
final class TrashService {
    private nonisolated static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "trash")
    private nonisolated static let readFailureLogged = OSAllocatedUnfairLock(initialState: false)
    private static let watchedInterval = Duration.seconds(60)
    private static let unwatchedInterval = Duration.seconds(5)
    private static let changeDebounce = Duration.milliseconds(300)

    /// 마지막으로 읽은 상태입니다. 아직 읽지 않았으면 nil입니다.
    private(set) var status: TrashStatus?

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var activationObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var volumeObservers: [any NSObjectProtocol] = []
    @ObservationIgnored private var trashWatcher: FSEventStreamRef?
    @ObservationIgnored private var changeTask: Task<Void, Never>?

    /// 비우기 메뉴를 켤 상태입니다. 상태를 모르거나 읽지 못했을 때도 켜 두어 비우기를 눌렀을 때 권한 안내를 볼 수 있게 합니다.
    var canEmpty: Bool { status != .empty }

    /// 아이콘 이름입니다. 항목이 있을 때만 채운 휴지통을 씁니다.
    private static let dockBundle = Bundle(path: "/System/Library/CoreServices/Dock.app")

    /// 독의 밝은 반투명 휴지통 아이콘입니다. 비었는지에 따라 빈 휴지통과 찬 휴지통을 고르고, 독 리소스가 없으면 AppKit 기본 아이콘을 씁니다.
    var icon: NSImage {
        let isFull = if case .full = status { true } else { false }
        return Self.dockBundle?.image(forResource: isFull ? "trashfull" : "trashempty")
            ?? NSImage(named: isFull ? NSImage.trashFullName : NSImage.trashEmptyName)
            ?? NSImage()
    }

    /// 접근성 값입니다. 상태를 모르면 nil입니다.
    var accessibilityValue: String? {
        switch status {
        case .empty: "비어 있음"
        case .full(let count): "항목 \(count)개"
        case .unreadable, .denied, nil: nil
        }
    }

    /// 이름표 문구입니다.
    var tooltip: String {
        switch status {
        case .empty: "휴지통 — 비어 있음"
        case .full(let count): "휴지통 — 항목 \(count)개"
        case .unreadable, .denied, nil: "휴지통"
        }
    }

    /// 읽기를 시작하고, 앱이 활성화될 때마다 `retryIfDenied`를 부릅니다.
    func start() {
        if activationObserver == nil {
            activationObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.retryIfDenied() }
            }
        }
        startWatching()
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, await self.refresh() else { return }
                try? await Task.sleep(for: self.trashWatcher == nil ? Self.unwatchedInterval : Self.watchedInterval)
            }
        }
    }

    /// 홈 휴지통 폴더의 항목 변화와 볼륨 연결·해제를 감시합니다.
    private func startWatching() {
        if volumeObservers.isEmpty {
            let center = NSWorkspace.shared.notificationCenter
            volumeObservers = [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification].map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.trashDidChange() }
                }
            }
        }
        guard trashWatcher == nil else { return }
        let path = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash").path
        // 이 서비스는 앱이 끝날 때까지 살아 있어 소유하지 않는 참조로 넘깁니다.
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let service = Unmanaged<TrashService>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { service.trashDidChange() }
        }
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            Self.logger.notice("trash folder not watchable; reading every 5s")
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return
        }
        trashWatcher = stream
    }

    /// 짧은 시간 안에 온 변화를 모아 한 번 읽습니다.
    private func trashDidChange() {
        guard status != .denied else { return }
        changeTask?.cancel()
        changeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.changeDebounce)
            guard !Task.isCancelled, let self else { return }
            await self.refresh()
        }
    }

    /// 자동화 권한이 없어 멈춘 상태라면 읽기를 다시 시작합니다. 다시 읽어도 거부되면 멈춥니다.
    func retryIfDenied() {
        if status == .denied { start() }
    }

    /// 상태를 한 번 읽습니다. 자동화 권한이 없어 읽기를 멈춰야 하면 false입니다.
    @discardableResult
    private func refresh() async -> Bool {
        let read = await Self.readStatus()
        guard !Task.isCancelled else { return false }
        status = read
        if read == .denied {
            task?.cancel()
            task = nil
            return false
        }
        return true
    }

    /// 휴지통 폴더를 Finder에서 엽니다.
    func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash"))
    }

    private static let escapeKeyCode: UInt16 = 53

    /// 비우기 확인 대화상자입니다. 취소 버튼이 기본 버튼이라 Return이 취소이고, 비우기 버튼은 단축키 없이 Tab·Space로만 누릅니다.
    /// NSAlert는 기본 버튼에 Return을 주고 그 버튼의 Esc 단축키를 지우므로 Esc는 `confirmEmpty()`가 따로 받습니다.
    static func makeEmptyConfirmation() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "휴지통에 있는 항목을 영구적으로 지우겠습니까?"
        alert.informativeText = "이 동작은 취소할 수 없습니다."
        let confirm = alert.addButton(withTitle: "휴지통 비우기")
        confirm.hasDestructiveAction = true
        confirm.keyEquivalent = ""
        let cancel = alert.addButton(withTitle: "취소")
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        return alert
    }

    /// 확인 대화상자를 모달로 띄우고 "휴지통 비우기"가 눌렸을 때만 true를 돌려줍니다. Return과 Esc는 모두 취소입니다.
    private static func confirmEmpty() -> Bool {
        let alert = makeEmptyConfirmation()
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == escapeKeyCode else { return event }
            MainActor.assumeIsolated { NSApp.stopModal(withCode: .alertSecondButtonReturn) }
            return nil
        }
        defer { monitor.map(NSEvent.removeMonitor) }
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// 확인 대화상자를 보인 뒤 Finder에게 휴지통을 비우게 합니다.
    func emptyTrash() {
        NSApp.activate()
        guard Self.confirmEmpty() else { return }

        let process = Self.osascriptProcess("tell application \"Finder\" to empty trash")
        let errors = Pipe()
        process.standardError = errors
        process.terminationHandler = { [weak self] finished in
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let failed = finished.terminationStatus != 0
            Task { @MainActor in
                if failed, !Self.isUserCanceled(message) { Self.showEmptyFailure(message) }
                await self?.refresh()
            }
        }
        do {
            try process.run()
        } catch {
            Self.showEmptyFailure(error.localizedDescription)
        }
    }

    /// 항목을 하나씩 휴지통으로 옮깁니다. 실패한 항목은 기록만 하고 넘어갑니다.
    func moveToTrash(_ urls: [URL]) {
        Task {
            await Task.detached {
                for url in urls {
                    do {
                        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    } catch {
                        Self.logger.error("trash failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
            }.value
            if status != .denied { await refresh() }
        }
    }

    /// Finder에게 휴지통 항목 수를 물어 상태를 메인 액터 밖에서 확인합니다.
    /// 실행 실패, 0이 아닌 종료 상태, 해석할 수 없는 출력은 읽지 못한 것으로 보고, 첫 실패만 기록합니다.
    private nonisolated static func readStatus() async -> TrashStatus {
        await Task.detached {
            let process = osascriptProcess("tell application \"Finder\" to count items of trash")
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            do {
                try process.run()
                let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + readTimeoutSeconds, execute: timeout)
                defer { timeout.cancel() }
                let out = output.fileHandleForReading.readDataToEndOfFile()
                let err = errors.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    let message = String(data: err, encoding: .utf8) ?? "status \(process.terminationStatus)"
                    logReadFailure(message)
                    return isAutomationDenied(message) ? .denied : .unreadable
                }
                let text = String(data: out, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard let count = Int(text) else {
                    logReadFailure("unexpected output: \(text)")
                    return .unreadable
                }
                return count > 0 ? .full(count: count) : .empty
            } catch {
                logReadFailure(error.localizedDescription)
                return .unreadable
            }
        }.value
    }

    /// 이 시간 안에 끝나지 않는 읽기는 중단하고 읽지 못한 것으로 봅니다.
    private nonisolated static let readTimeoutSeconds = 10.0

    private nonisolated static func isUserCanceled(_ message: String) -> Bool {
        message.contains("(-128)")
    }

    private nonisolated static func isAutomationDenied(_ message: String) -> Bool {
        message.contains("-1743")
    }

    private nonisolated static func logReadFailure(_ message: String) {
        let first = readFailureLogged.withLock { logged in
            defer { logged = true }
            return !logged
        }
        if first { logger.info("cannot read trash: \(message, privacy: .public)") }
    }

    private nonisolated static func osascriptProcess(_ script: String) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        return process
    }

    /// 자동화 권한이 없을 때(-1743)는 권한을 켜는 위치를 알리고, 그 밖에는 오류 내용을 보입니다.
    private static func showEmptyFailure(_ message: String) {
        logger.error("empty trash failed: \(message, privacy: .public)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "휴지통을 비우지 못했습니다"
        if isAutomationDenied(message) {
            alert.informativeText = "Finder를 제어할 권한이 필요합니다. 시스템 설정 > 개인정보 보호 및 보안 > 자동화에서 Taskbar가 Finder를 제어하도록 허용해야 합니다."
        } else {
            alert.informativeText = message.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        alert.addButton(withTitle: "확인")
        NSApp.activate()
        alert.runModal()
    }
}
