/// 포인터가 올라가 있는 곳입니다. 앱 버튼은 실행 중인 앱의 버튼만 해당합니다.
public enum HoverKeyTarget: Sendable, Equatable {
    case appButton
    case previewWindow
}

public enum HoverKeyAction: Sendable, Equatable {
    case quitApp
    case closeWindow
}

public enum HoverKeyDecision: Sendable, Equatable {
    /// 키를 그대로 앱에 넘깁니다.
    case passThrough
    /// 키를 삼키지만 아무것도 하지 않습니다(키 반복).
    case ignore
    case perform(HoverKeyAction)
}

/// 포인터를 올린 채 누르는 Q·W 단축키의 판단입니다. 글자는 입력 소스 아래의 영문 자판 배열에서 그 키가 만드는 글자입니다.
public enum HoverKeys {
    /// 수식키 없이 누른 q는 버튼과 미리보기에서 앱 종료, w는 미리보기에서 창 닫기입니다(대소문자 무관). 그 밖의 키는 넘깁니다.
    public static func decide(target: HoverKeyTarget?, character: Character?, hasModifiers: Bool, isRepeat: Bool) -> HoverKeyDecision {
        guard let target, !hasModifiers, let character else { return .passThrough }
        let action: HoverKeyAction
        switch (character.lowercased(), target) {
        case ("q", _): action = .quitApp
        case ("w", .previewWindow): action = .closeWindow
        default: return .passThrough
        }
        return isRepeat ? .ignore : .perform(action)
    }
}
