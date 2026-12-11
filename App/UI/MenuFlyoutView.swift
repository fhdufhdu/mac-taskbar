import AppKit
import Observation
import SwiftUI
import TaskbarCore

/// 우클릭 메뉴의 항목 하나입니다.
struct MenuItem {
    /// Option을 누르는 동안 항목 대신 보이는 제목과 동작입니다.
    struct Alternate {
        let title: String
        let action: @MainActor () -> Void
    }

    var title: String
    var isEnabled = true
    var isChecked = false
    /// 왼쪽 16pt 슬롯에 그리는 SF Symbol 이름입니다. 체크와 `leadingImage`가 우선합니다.
    var leadingSymbol: String?
    /// 왼쪽 16pt 슬롯에 그리는 그림(앱 아이콘 등)입니다. 체크가 있으면 체크가 우선합니다.
    var leadingImage: NSImage?
    /// 오른쪽에 `text-secondary`로 그리는 보조 글자입니다.
    var trailingText: String?
    var action: (@MainActor () -> Void)?
    /// 값이 있으면 하위 메뉴 패널을 여는 항목입니다.
    var submenu: [MenuEntry]?
    var optionAlternate: Alternate?

    func title(optionDown: Bool) -> String {
        optionDown ? optionAlternate?.title ?? title : title
    }

    func action(optionDown: Bool) -> (@MainActor () -> Void)? {
        optionDown ? optionAlternate?.action ?? action : action
    }
}

enum MenuEntry {
    case item(MenuItem)
    case separator
    /// 아래 항목 묶음의 제목입니다. 고를 수 없는 회색 작은 글자로 그립니다.
    case header(String)
}

/// 화면에 보이는 줄 하나입니다. `item`과 `header`가 모두 nil이면 구분선입니다.
struct MenuRow: Identifiable {
    /// 항목 위치(`"0"`, `"1"`, ...)입니다.
    let id: String
    let item: MenuItem?
    var header: String?
}

/// 우클릭 메뉴 패널 하나의 상태와 키보드 조작입니다. 하위 메뉴는 부모 항목 오른쪽의 별도 패널(자식 `MenuModel`)로 엽니다.
@MainActor @Observable
final class MenuModel {
    private static let font = NSFont.systemFont(ofSize: TaskbarMetrics.bodyFontSize)
    private static let trailingFont = NSFont.systemFont(ofSize: TaskbarMetrics.captionFontSize)
    private static let chevronWidth: CGFloat = 10
    /// 제목이 이보다 길면 말줄임으로 줄입니다.
    private static let maxTitleWidth: CGFloat = 320

    let entries: [MenuEntry]
    let label: String
    /// 가장 긴 줄(Option 대체 제목, 보조 글자, 하위 메뉴 화살표 포함)에 맞춘 메뉴 너비입니다.
    let width: CGFloat
    /// 하위 메뉴 패널의 모델이면 true입니다. 하위 메뉴 안에서는 하위 메뉴를 열지 않습니다.
    let isSubmenu: Bool
    private(set) var optionDown: Bool
    /// 키보드로 고른 줄의 `id`입니다. 키보드를 쓰기 전에는 nil입니다.
    var selection: String? {
        didSet { if selection != oldValue { keyboardWins = true } }
    }
    /// 키보드로 고른 줄이 있으면 true입니다. 포인터가 움직이면 false로 돌아가 호버 모양이 다시 보입니다.
    private(set) var keyboardWins = false
    /// 하위 메뉴 패널이 열려 있는 줄의 `id`입니다.
    private(set) var openSubmenuRow: String?
    /// 값이 바뀔 때마다 뷰가 키보드 포커스를 다시 가져옵니다. 하위 메뉴에서 돌아올 때 올립니다.
    private(set) var focusRequest = 0

    @ObservationIgnored private let owner: String
    @ObservationIgnored private var flagsMonitor: Any?
    @ObservationIgnored private var lastPointerLocation = NSEvent.mouseLocation

    init(entries: [MenuEntry], label: String, owner: String, keyboard: Bool, isSubmenu: Bool = false) {
        self.entries = entries
        self.label = label
        self.owner = owner
        self.isSubmenu = isSubmenu
        optionDown = NSEvent.modifierFlags.contains(.option)
        width = MenuMetrics.bodyWidth(textWidth: Self.maxTextWidth(of: entries))
        if keyboard { selection = rows.first { $0.item?.isEnabled == true }?.id }
        keyboardWins = selection != nil
    }

    /// Option 키 변화를 보기 시작합니다. 메뉴가 닫히면 `stop()`을 부릅니다.
    func start() {
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let down = event.modifierFlags.contains(.option)
            MainActor.assumeIsolated { self?.optionDown = down }
            return event
        }
    }

    func stop() {
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        flagsMonitor = nil
    }

    var rows: [MenuRow] {
        entries.enumerated().map { index, entry in
            switch entry {
            case .item(let item): MenuRow(id: String(index), item: item)
            case .separator: MenuRow(id: String(index), item: nil)
            case .header(let title): MenuRow(id: String(index), item: nil, header: title)
            }
        }
    }

    private var selectableRows: [MenuRow] { rows.filter { $0.item?.isEnabled == true } }

    private func item(_ id: String) -> MenuItem? { rows.first { $0.id == id }?.item }

    // MARK: 조작

    /// 줄을 활성화합니다. 하위 메뉴가 있으면 하위 메뉴 패널을 열고 키보드 포커스를 넘기며, 아니면 메뉴를 닫고 동작을 실행합니다.
    func activate(_ id: String) {
        guard let item = item(id), item.isEnabled else { return }
        if item.submenu != nil {
            openSubmenu(id, keyboard: true)
            return
        }
        let action = item.action(optionDown: optionDown)
        FlyoutController.shared.close(owner: owner)
        action?()
    }

    func activateSelected() {
        if let selection { activate(selection) }
    }

    func moveSelection(by delta: Int) {
        let items = selectableRows
        guard !items.isEmpty else { return }
        if let selection, let index = items.firstIndex(where: { $0.id == selection }) {
            self.selection = items[(index + delta + items.count) % items.count].id
        } else {
            selection = (delta > 0 ? items.first : items.last)?.id
        }
        closeSubmenuUnlessSelected()
    }

    /// 오른쪽 화살표입니다. 고른 항목의 하위 메뉴를 열고 첫 항목을 고릅니다.
    func expandSelected() {
        guard let selection else { return }
        openSubmenu(selection, keyboard: true)
    }

    /// 왼쪽 화살표입니다. 하위 메뉴 패널이면 그 패널을 닫고 부모 항목으로 돌아가며, 첫 단계 메뉴면 메뉴를 닫습니다.
    func collapseOrClose() {
        if isSubmenu {
            FlyoutController.shared.closeSubmenu()
        } else {
            FlyoutController.shared.close(owner: owner)
        }
    }

    /// 글자를 치면 그 글자로 시작하는 다음 항목을 고릅니다.
    func typeahead(_ characters: String) {
        let query = characters.lowercased()
        let items = selectableRows
        guard !query.isEmpty, !items.isEmpty else { return }
        let start = items.firstIndex { $0.id == selection }.map { $0 + 1 } ?? 0
        for offset in 0..<items.count {
            let row = items[(start + offset) % items.count]
            if row.item?.title(optionDown: optionDown).lowercased().hasPrefix(query) == true {
                selection = row.id
                closeSubmenuUnlessSelected()
                return
            }
        }
    }

    /// 포인터가 줄 위에서 실제로 움직였으면 키보드로 고른 줄을 풀고 호버 모양이 보이게 한 뒤 true를 돌려줍니다.
    /// 메뉴가 제자리의 포인터 아래에 열리거나 내용이 바뀌어 생긴 호버 알림은 위치가 같으므로 무시합니다.
    func pointerMoved() -> Bool {
        let location = NSEvent.mouseLocation
        guard location != lastPointerLocation else { return false }
        lastPointerLocation = location
        if keyboardWins {
            selection = nil
            keyboardWins = false
        }
        return true
    }

    /// 포인터가 줄 위에 있을 때 부릅니다. 하위 메뉴가 있는 줄이면 패널을 열고, 다른 줄이면 열려 있는 하위 메뉴를 닫습니다.
    func pointerEntered(_ id: String) {
        guard !isSubmenu else { return }
        if item(id)?.submenu != nil, item(id)?.isEnabled == true {
            openSubmenu(id, keyboard: false)
        } else if openSubmenuRow != nil {
            FlyoutController.shared.closeSubmenu()
        }
    }

    func accessibilityTitle(of item: MenuItem) -> String {
        var title = item.title(optionDown: optionDown)
        if item.submenu != nil { title += ", 하위 메뉴" }
        return title
    }

    /// 하위 메뉴 패널이 닫힐 때 컨트롤러가 부릅니다. 하위 메뉴가 키 창이었으면 그 부모 항목을 고르고 키보드 포커스를 돌려받습니다.
    fileprivate func submenuDidClose(returningKey: Bool) {
        let row = openSubmenuRow
        openSubmenuRow = nil
        guard returningKey, let row else { return }
        selection = row
        focusRequest += 1
    }

    /// `id` 줄의 하위 메뉴 패널을 엽니다. `keyboard`가 true면 패널이 키 창이 되고 첫 항목을 고릅니다.
    private func openSubmenu(_ id: String, keyboard: Bool) {
        guard !isSubmenu, let item = item(id), item.isEnabled, let submenu = item.submenu else { return }
        if openSubmenuRow == id {
            if keyboard { FlyoutController.shared.focusSubmenu() }
            return
        }
        let content = MenuFlyout.makeContent(
            entries: submenu, label: "\(item.title) 하위 메뉴", owner: owner, keyboard: keyboard, isSubmenu: true)
        FlyoutController.shared.showSubmenu(
            content: content, owner: owner, offsetFromCardTop: heightAbove(id), takesKey: keyboard
        ) { [weak self] returningKey in self?.submenuDidClose(returningKey: returningKey) }
        openSubmenuRow = id
    }

    private func closeSubmenuUnlessSelected() {
        if let openSubmenuRow, openSubmenuRow != selection { FlyoutController.shared.closeSubmenu() }
    }

    // MARK: 치수

    /// `id` 줄 위에 쌓인 줄들의 높이 합입니다. 하위 메뉴 패널의 위 끝은 카드 위 끝에서 이만큼 아래입니다.
    private func heightAbove(_ id: String) -> CGFloat {
        var height: CGFloat = 0
        for row in rows {
            if row.id == id { break }
            height += row.item == nil && row.header == nil ? MenuMetrics.separatorHeight : DesignTokens.menuItemHeight
        }
        return height
    }

    private static func maxTextWidth(of entries: [MenuEntry]) -> CGFloat {
        entries.reduce(0) { widest, entry in
            guard case .item(let item) = entry else { return widest }
            var width = min(textWidth(item.title, font), maxTitleWidth)
            if let alternate = item.optionAlternate { width = max(width, textWidth(alternate.title, font)) }
            if let trailing = item.trailingText { width += DesignTokens.space12 + textWidth(trailing, trailingFont) }
            if item.submenu != nil { width += DesignTokens.space12 + chevronWidth }
            return max(widest, width)
        }
    }

    private static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}

/// 앱 버튼이나 휴지통 위에 띄우는 우클릭 메뉴 내용입니다. 꼬리 없이 플라이아웃 재질 위에 항목을 쌓습니다.
struct MenuFlyoutView: View {
    let model: MenuModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.rows) { row in
                if let item = row.item {
                    MenuItemRow(model: model, row: row, item: item)
                } else if let header = row.header {
                    Text(header)
                        .font(.system(size: TaskbarMetrics.captionFontSize))
                        .foregroundStyle(Theme.swiftUIColor(DesignTokens.textSecondary))
                        .padding(.horizontal, DesignTokens.space12)
                        .frame(maxWidth: .infinity, minHeight: DesignTokens.menuItemHeight, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    Rectangle()
                        .fill(Theme.swiftUIColor(DesignTokens.menuSeparator))
                        .frame(height: 1)
                        .padding(.horizontal, -DesignTokens.space4)
                        .padding(.vertical, DesignTokens.space4)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(DesignTokens.space4)
        .frame(width: model.width)
        .fixedSize(horizontal: false, vertical: true)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onChange(of: model.focusRequest) { isFocused = true }
        .onKeyPress(phases: .down) { press in
            switch press.key {
            case .upArrow: model.moveSelection(by: -1)
            case .downArrow: model.moveSelection(by: 1)
            case .rightArrow: model.expandSelected()
            case .leftArrow: model.collapseOrClose()
            case .return, .space: model.activateSelected()
            case .tab: return .ignored
            default:
                let isPlain = press.modifiers.isDisjoint(with: [.command, .control])
                guard isPlain, !press.characters.isEmpty else { return .ignored }
                model.typeahead(press.characters)
            }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.label)
    }
}

private struct MenuItemRow: View {
    let model: MenuModel
    let row: MenuRow
    let item: MenuItem
    @State private var isHovering = false
    @State private var isPressed = false

    private var isSelected: Bool { model.selection == row.id }

    var body: some View {
        Button { model.activate(row.id) } label: { content }
            .buttonStyle(PressReportingStyle(isPressed: $isPressed))
            .disabled(!item.isEnabled)
            .onContinuousHover { phase in
                switch phase {
                case .active:
                    isHovering = true
                    if model.pointerMoved() { model.pointerEntered(row.id) }
                case .ended:
                    isHovering = false
                }
            }
            .accessibilityLabel(model.accessibilityTitle(of: item))
            .accessibilityAddTraits(item.isChecked ? .isSelected : [])
    }

    private var content: some View {
        HStack(spacing: DesignTokens.space12) {
            slot
                .frame(width: MenuMetrics.leadingSlotWidth)
                .accessibilityHidden(true)
            Text(item.title(optionDown: model.optionDown))
                .font(.system(size: TaskbarMetrics.bodyFontSize))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing = item.trailingText {
                Text(trailing)
                    .font(.system(size: TaskbarMetrics.captionFontSize))
                    .foregroundStyle(Theme.swiftUIColor(DesignTokens.textSecondary))
            }
            if item.submenu != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Theme.swiftUIColor(item.isEnabled ? DesignTokens.textPrimary : DesignTokens.textDisabled))
        .padding(.leading, DesignTokens.space12)
        .padding(.trailing, DesignTokens.space12)
        .frame(height: DesignTokens.menuItemHeight)
        .background(RoundedRectangle(cornerRadius: DesignTokens.radiusSm).fill(fill))
        .flyoutFocusRing(isSelected, radius: DesignTokens.radiusSm)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var slot: some View {
        if item.isChecked {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
        } else if let image = item.leadingImage {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: MenuMetrics.leadingSlotWidth, height: MenuMetrics.leadingSlotWidth)
        } else if let symbol = item.leadingSymbol {
            Image(systemName: symbol).font(.system(size: 12))
        }
    }

    private var fill: Color {
        guard item.isEnabled else { return .clear }
        if isPressed { return Theme.swiftUIColor(DesignTokens.itemPressed) }
        return (isHovering && !model.keyboardWins) || isSelected ? Theme.swiftUIColor(DesignTokens.itemHover) : .clear
    }
}

/// 메뉴를 담아 플라이아웃에 올릴 내용 뷰를 만듭니다.
@MainActor
enum MenuFlyout {
    /// `keyboard`가 true면 첫 항목을 골라 둡니다. `isSubmenu`는 하위 메뉴 패널의 내용일 때 true입니다.
    static func makeContent(entries: [MenuEntry], label: String, owner: String, keyboard: Bool, isSubmenu: Bool = false) -> NSView {
        let model = MenuModel(entries: entries, label: label, owner: owner, keyboard: keyboard, isSubmenu: isSubmenu)
        let view = FlyoutHostingView(rootView: MenuFlyoutView(model: model))
        view.onDismiss = { [weak model] in model?.stop() }
        model.start()
        return view
    }
}

/// 우클릭이나 Control+클릭이 들어올 때만 `onOpen`을 부르는 투명 오버레이입니다. 그 밖의 마우스 입력은 아래 버튼으로 통과합니다.
struct ContextMenuTrigger: NSViewRepresentable {
    let onOpen: () -> Void

    func makeNSView(context: Context) -> TriggerView { TriggerView() }

    func updateNSView(_ view: TriggerView, context: Context) {
        view.onOpen = onOpen
    }

    final class TriggerView: NSView {
        var onOpen: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let isMenuClick = event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return isMenuClick ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { onOpen?() }

        override func mouseDown(with event: NSEvent) { onOpen?() }
    }
}
