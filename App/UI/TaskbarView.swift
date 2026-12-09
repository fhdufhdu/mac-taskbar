import AppKit
import Observation
import SwiftUI
import TaskbarCore

/// 한 화면의 작업표시줄이 그릴 내용입니다. 컨트롤러가 값을 채우고 뷰가 읽습니다.
@MainActor @Observable
final class ScreenModel {
    private(set) var items: [TaskbarItem] = []
    private(set) var layout: LayoutResult?

    func apply(items newItems: [TaskbarItem], layout newLayout: LayoutResult) {
        if items != newItems { items = newItems }
        if layout != newLayout { layout = newLayout }
    }
}

/// 모니터 아래쪽 막대 전체입니다. 배경 재질, 앱 버튼, 구분선, 휴지통을 놓습니다.
struct TaskbarView: View {
    let store: TaskbarStore
    let model: ScreenModel

    var body: some View {
        let _ = store.accessibilityRevision
        ZStack(alignment: .topLeading) {
            background
            if let layout = model.layout {
                ForEach(Array(zip(model.items, layout.buttonFrames)), id: \.0.id) { item, frame in
                    TaskbarButtonView(item: item, frame: frame, labelMode: layout.labelMode, sizeClass: layout.sizeClass)
                        .offset(x: frame.minX, y: frame.minY)
                }
                Rectangle()
                    .fill(Theme.swiftUIColor(DesignTokens.divider))
                    .frame(width: TaskbarMetrics.dividerWidth, height: TaskbarMetrics.dividerHeight)
                    .offset(x: layout.dividerX, y: (layout.barHeight - TaskbarMetrics.dividerHeight) / 2)
                TrashButtonView(frame: layout.trashFrame, sizeClass: layout.sizeClass)
                    .offset(x: layout.trashFrame.minX, y: layout.trashFrame.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(store)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("작업표시줄")
    }

    private var background: some View {
        ZStack(alignment: .top) {
            if Theme.reduceTransparency {
                Theme.swiftUIColor(DesignTokens.taskbarBgSolid)
            } else {
                VisualEffectBackground()
                Theme.swiftUIColor(DesignTokens.taskbarBg)
            }
            Rectangle()
                .fill(Theme.swiftUIStroke(DesignTokens.taskbarStroke))
                .frame(height: 1)
        }
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
