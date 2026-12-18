import Foundation

/// 작업표시줄이 창으로 다루는 손쉬운 사용 창을 고릅니다.
public enum WindowFilter {
    private static let listedSubroles: Set<String> = ["AXStandardWindow", "AXDialog", "AXFloatingWindow"]
    private static let finderBundleID = "com.apple.finder"
    /// 이 크기(pt) 이하인 제목 없는 대화상자는 시스템 보조 창으로 봅니다.
    private static let accessoryMaxSide = 100.0

    /// `subrole`이 표준 창, 대화상자, 플로팅 창이거나 읽지 못한(nil) 값이면 true입니다.
    public static func isListedSubrole(_ subrole: String?) -> Bool {
        subrole.map(listedSubroles.contains) ?? true
    }

    /// 표준 창, 대화상자, 플로팅 창만 창으로 다룹니다. `subrole`을 읽지 못했으면 창으로 다룹니다.
    /// 제목 없고 가로·세로가 모두 100pt 이하인 대화상자는 뺍니다. macOS가 앱 안에 띄우는
    /// 입력 소스 표시기(84×77)와 Writing Tools 버튼(53×48)이 이런 창입니다.
    /// Finder의 제목 없는 창(바탕화면 창)은 뺍니다. `size`는 창 크기이고, 모르면 nil입니다.
    public static func isListed(bundleID: String?, subrole: String?, title: String, size: CGSize? = nil) -> Bool {
        if !isListedSubrole(subrole) { return false }
        let untitled = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if subrole == "AXDialog", untitled, let size, size.width <= accessoryMaxSide, size.height <= accessoryMaxSide {
            return false
        }
        if bundleID == finderBundleID, untitled { return false }
        return true
    }
}
