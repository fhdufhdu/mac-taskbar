import SwiftUI
import TaskbarCore

/// 앱 버튼의 배경 카드입니다. 두 장이면 앞 카드가 오른쪽에서 조금 줄고, 그 자리에 뒤 카드의 오른쪽 가장자리가 보입니다.
/// 카드 수와 상관없이 전체 크기는 버튼 크기와 같습니다.
struct ButtonCardsView: View {
    let isStacked: Bool
    let fill: Color
    /// nil이면 테두리를 그리지 않습니다.
    let stroke: Color?
    let needsAttention: Bool

    private static let inset = DesignTokens.buttonStackPeek + DesignTokens.buttonStackGap

    var body: some View {
        ZStack {
            if isStacked {
                card
                    .padding(.vertical, DesignTokens.buttonStackGap)
                    .mask { BackCardRegion(frontInset: Self.inset, gap: DesignTokens.buttonStackGap).fill(style: FillStyle(eoFill: true)) }
            }
            ZStack {
                card
                if needsAttention { AttentionFillView(flashes: !Theme.reduceMotion) }
            }
            .padding(.trailing, isStacked ? Self.inset : 0)
        }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
            .fill(fill)
            .overlay {
                if let stroke { RoundedRectangle(cornerRadius: DesignTokens.radiusSm).strokeBorder(stroke, lineWidth: 1) }
            }
    }
}

/// 뒤 카드가 보이는 영역입니다. 앞 카드와 그 둘레의 틈을 뺀 나머지라, 반투명한 채움이 겹쳐 짙어지지 않습니다.
private struct BackCardRegion: Shape {
    let frontInset: CGFloat
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        var front = rect
        front.size.width -= frontInset
        front = front.insetBy(dx: -gap, dy: -gap)
        var path = Path(rect.insetBy(dx: -gap, dy: -gap))
        path.addPath(Path(roundedRect: front, cornerRadius: DesignTokens.radiusSm + gap, style: .continuous))
        return path
    }
}
