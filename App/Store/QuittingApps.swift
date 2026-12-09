import Observation

/// 작업표시줄에서 종료를 요청했지만 아직 끝나지 않은 앱의 pid입니다. 버튼은 이 앱을 흐리게 그립니다.
@MainActor
@Observable
final class QuittingApps {
    static let shared = QuittingApps()

    /// 이 시간이 지나도 끝나지 않은 앱은 종료를 취소한 것으로 보고 원래대로 그립니다.
    private static let timeout = Duration.seconds(5)

    private(set) var pids: Set<Int32> = []

    func mark(_ pid: Int32) {
        pids.insert(pid)
        Task { [weak self] in
            try? await Task.sleep(for: Self.timeout)
            self?.pids.remove(pid)
        }
    }

    /// 실행 중이지 않은 pid를 지웁니다.
    func prune(running: Set<Int32>) {
        if !pids.isSubset(of: running) { pids.formIntersection(running) }
    }
}
