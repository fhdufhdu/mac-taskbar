/// 작업표시줄이 창으로 다루는 손쉬운 사용 창을 고릅니다.
public enum WindowFilter {
    private static let listedSubroles: Set<String> = ["AXStandardWindow", "AXDialog", "AXFloatingWindow"]
    private static let finderBundleID = "com.apple.finder"
    /// 플로팅 창 레벨(`NSFloatingWindowLevel`)의 창 서버 레이어입니다.
    private static let floatingLayer = 3

    /// `subrole`이 표준 창, 대화상자, 플로팅 창이거나 읽지 못한(nil) 값이면 true입니다.
    public static func isListedSubrole(_ subrole: String?) -> Bool {
        subrole.map(listedSubroles.contains) ?? true
    }

    /// 표준 창, 대화상자, 플로팅 창만 창으로 다룹니다. `subrole`을 읽지 못했으면 창으로 다룹니다.
    /// 플로팅 레이어의 대화상자는 뺍니다. macOS가 입력창 옆에 띄우는 입력 소스 표시기가 앱 안의 이런 창입니다.
    /// Finder의 제목 없는 창(바탕화면 창)은 뺍니다. `layer`는 창 서버 레이어이고, 모르면 nil입니다.
    public static func isListed(bundleID: String?, subrole: String?, title: String, layer: Int? = nil) -> Bool {
        if !isListedSubrole(subrole) { return false }
        if subrole == "AXDialog", layer == floatingLayer { return false }
        if bundleID == finderBundleID, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return true
    }
}
