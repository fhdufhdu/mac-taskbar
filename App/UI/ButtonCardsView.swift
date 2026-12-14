import SwiftUI
import TaskbarCore

/// 작업표시줄 버튼의 배경 카드입니다. 카드는 1pt 테두리와 그 안쪽 채움으로 이루어지고, 둘은 겹치지 않아 테두리가 막대 배경 위에 놓입니다.
/// 두 장이면 앞 카드가 오른쪽에서 조금 줄고, 그 자리에 뒤 카드의 오른쪽 가장자리가 보입니다.
/// 카드 수와 상관없이 전체 크기는 버튼 크기와 같습니다.
struct ButtonCardsView: View {
    /// 배경이 없으면 0, 한 장이면 1, 겹친 두 장이면 2입니다.
    let count: Int
    let fill: Color
    var needsAttention = false

    private static let inset = DesignTokens.buttonStackPeek + DesignTokens.buttonStackGap

    var body: some View {
        ZStack {
            if count == 2 {
                card
                    .mask { BackCardRegion(frontInset: Self.inset, gap: DesignTokens.buttonStackGap).fill(style: FillStyle(eoFill: true)) }
            }
            ZStack {
                card
                if needsAttention {
                    AttentionFillView(flashes: !Theme.reduceMotion).padding(TaskbarMetrics.cardStrokeWidth)
                }
            }
            .padding(.trailing, count == 2 ? Self.inset : 0)
        }
    }

    private var card: some View {
        ZStack {
            RoundedRectangle(cornerRadius: TaskbarMetrics.cardFillRadius).fill(fill).padding(TaskbarMetrics.cardStrokeWidth)
            RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                .strokeBorder(Theme.swiftUIStroke(DesignTokens.buttonStroke), lineWidth: TaskbarMetrics.cardStrokeWidth)
                .mask { EdgeBand(isBottom: false) }
                .opacity(count == 0 ? 0 : 1)
            RoundedRectangle(cornerRadius: DesignTokens.radiusSm)
                .strokeBorder(Theme.swiftUIStroke(DesignTokens.buttonStrokeBottom), lineWidth: TaskbarMetrics.cardStrokeWidth)
                .mask { EdgeBand(isBottom: true) }
                .opacity(count == 0 ? 0 : 1)
        }
    }
}

/// 카드 테두리를 아래 변과 나머지로 나눕니다. 아래 변은 더 짙은 색으로 그립니다.
private struct EdgeBand: Shape {
    let isBottom: Bool

    func path(in rect: CGRect) -> Path {
        let (bottom, rest) = rect.divided(atDistance: TaskbarMetrics.cardStrokeWidth, from: .maxYEdge)
        return Path(isBottom ? bottom : rest)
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
