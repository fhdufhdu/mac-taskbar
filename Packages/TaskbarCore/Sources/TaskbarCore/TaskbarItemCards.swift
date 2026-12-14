extension TaskbarItem {
    /// 버튼 배경으로 그릴 카드 수입니다. 배경이 없으면 0, 창이 둘 이상이면 겹친 두 장, 그 밖에는 한 장입니다.
    public func cardCount(hasBackground: Bool) -> Int {
        guard hasBackground else { return 0 }
        return windows.count >= 2 ? 2 : 1
    }
}
