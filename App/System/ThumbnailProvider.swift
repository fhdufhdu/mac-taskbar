import AppKit
import OSLog
import ScreenCaptureKit
import TaskbarCore

/// 창 썸네일을 ScreenCaptureKit으로 캡처합니다.
@MainActor
final class ThumbnailProvider {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "thumbnails")

    /// 창 서버 번호별로 마지막에 받은 `SCWindow`입니다. 모든 대상 창이 여기 있으면 공유 가능한 창 목록을 다시 받지 않습니다.
    private var known: [CGWindowID: SCWindow] = [:]

    /// `windows` 가운데 최소화되지 않은 창을 `maxSize`(픽셀) 안에 비율을 지켜 맞춘 이미지로 캡처해 창 ID별로 돌려줍니다.
    /// `SCWindow`는 창 서버 번호가 같은 창으로 맞춥니다. 번호를 모르는 창만 제목과 프레임이 가까운 창으로 맞춥니다.
    func thumbnails(for windows: [WindowSummary], pid: Int32, maxSize: CGSize) async -> [String: CGImage] {
        let targets = windows.filter { !$0.isMinimized }
        guard !targets.isEmpty, ScreenRecordingPermission.isGranted else { return [:] }
        let cached = targets.compactMap { target in target.windowNumber.flatMap { known[$0] }.map { (target, $0) } }
        if cached.count == targets.count {
            var images: [String: CGImage] = [:]
            for (target, window) in cached {
                guard !Task.isCancelled else { break }
                if let image = await capture(window, size: target.frame?.size, maxSize: maxSize) {
                    images[target.id] = image
                } else {
                    // 캡처에 실패한 창은 다음 번에 창 목록을 새로 받아 다시 찾습니다.
                    known[window.windowID] = nil
                }
            }
            return images
        }
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            if Task.isCancelled { return [:] }
            Self.logger.error("shareable content failed: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var candidates = content.windows.filter { $0.owningApplication?.processID == pid && $0.windowLayer == 0 }
        for window in candidates { known[window.windowID] = window }
        var images: [String: CGImage] = [:]
        for target in targets {
            guard !Task.isCancelled else { break }
            guard let index = Self.bestMatch(for: target, in: candidates, primaryHeight: primaryHeight) else { continue }
            let window = candidates.remove(at: index)
            if let image = await capture(window, size: target.frame?.size, maxSize: maxSize) { images[target.id] = image }
        }
        return images
    }

    /// `size`는 창의 지금 크기입니다. 모르면 `SCWindow`를 받았을 때의 크기를 씁니다.
    private func capture(_ window: SCWindow, size current: CGSize?, maxSize: CGSize) async -> CGImage? {
        let size = current ?? window.frame.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(maxSize.width / size.width, maxSize.height / size.height)
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int((size.width * scale).rounded()))
        configuration.height = max(1, Int((size.height * scale).rounded()))
        configuration.showsCursor = false
        do {
            return try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration)
        } catch {
            Self.logger.error("capture failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 창 서버 번호가 같은 후보의 위치를 돌려줍니다. 번호를 모르면 제목이 같은 후보를 먼저 고르고, 그 안에서 프레임이 가장 가까운 후보를 고릅니다.
    private static func bestMatch(for target: WindowSummary, in candidates: [SCWindow], primaryHeight: Double) -> Int? {
        if let number = target.windowNumber {
            return candidates.firstIndex { $0.windowID == number }
        }
        let sameTitle = candidates.indices.filter { candidates[$0].title == target.title }
        let pool = sameTitle.isEmpty ? Array(candidates.indices) : sameTitle
        guard let frame = target.frame else { return pool.first }
        func distance(_ index: Int) -> Double {
            let other = ScreenCoordinates.flipped(candidates[index].frame, primaryScreenHeight: primaryHeight)
            return abs(other.minX - frame.minX) + abs(other.minY - frame.minY)
                + abs(other.width - frame.width) + abs(other.height - frame.height)
        }
        return pool.min { distance($0) < distance($1) }
    }
}
