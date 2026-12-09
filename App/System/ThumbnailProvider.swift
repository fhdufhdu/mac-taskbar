import AppKit
import OSLog
import ScreenCaptureKit
import TaskbarCore

/// 창 썸네일을 ScreenCaptureKit으로 캡처합니다.
@MainActor
final class ThumbnailProvider {
    private static let logger = Logger(subsystem: "app.taskbar.Taskbar", category: "thumbnails")

    /// `windows` 가운데 최소화되지 않은 창을 `maxSize`(픽셀) 안에 비율을 지켜 맞춘 이미지로 캡처해 창 ID별로 돌려줍니다.
    /// `SCWindow`는 창 서버 번호가 같은 창으로 맞춥니다. 번호를 모르는 창만 제목과 프레임이 가까운 창으로 맞춥니다.
    func thumbnails(for windows: [WindowSummary], pid: Int32, maxSize: CGSize) async -> [String: CGImage] {
        let targets = windows.filter { !$0.isMinimized }
        guard !targets.isEmpty, ScreenRecordingPermission.isGranted else { return [:] }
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
        var images: [String: CGImage] = [:]
        for target in targets {
            guard !Task.isCancelled else { break }
            guard let index = Self.bestMatch(for: target, in: candidates, primaryHeight: primaryHeight) else { continue }
            let window = candidates.remove(at: index)
            if let image = await capture(window, maxSize: maxSize) { images[target.id] = image }
        }
        return images
    }

    private func capture(_ window: SCWindow, maxSize: CGSize) async -> CGImage? {
        let size = window.frame.size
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
