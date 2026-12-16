import AppKit
import Observation
import TaskbarCore

extension NSScreen {
    /// 이 화면의 디스플레이 ID입니다.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// 다시 연결해도 바뀌지 않는 디스플레이 UUID 문자열입니다.
    var displayUUID: String? {
        guard let id = displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else {
            return nil
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// 고양이가 나올 화면을 고릅니다.
enum CatDisplays {
    /// `screens` 중 UUID가 `selected`에 있는 화면입니다. 하나도 없으면 주 화면(첫 화면)입니다.
    static func targets(_ screens: [NSScreen], selected: [String]) -> [NSScreen] {
        let chosen = screens.filter { $0.displayUUID.map(selected.contains) ?? false }
        if !chosen.isEmpty { return chosen }
        return screens.first.map { [$0] } ?? []
    }
}

/// 화면 하나의 고양이 패널과 시뮬레이션입니다.
@MainActor
private final class CatScreen {
    let box: CatSimBox
    let panel: NSPanel
    let view: CatLayerView
    /// 레이아웃·설정·화면이 바뀔 때 만든 세계입니다. 레이아웃이 없으면 nil입니다.
    var world: CatWorld?
    /// 직전 틱의 고양이 위치입니다. 움직임 판단에 씁니다.
    var lastPositions: [Int: CGPoint] = [:]

    init(box: CatSimBox, frame: NSRect) {
        self.box = box
        view = CatLayerView(frame: NSRect(origin: .zero, size: frame.size))
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        // 작업표시줄보다 한 층 위입니다.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityElement(false)
        panel.contentView = view
        panel.orderFrontRegardless()
    }

    func close() {
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
    }
}

/// 고른 화면마다 작업표시줄 위에 고양이 패널을 띄웁니다. 설정이 꺼져 있으면 패널과 시뮬레이션을 두지 않습니다.
/// 타이머 하나가 모든 화면의 시뮬레이션을 진행하고, 바뀐 고양이 레이어만 고칩니다.
@MainActor
final class CatOverlayController {
    /// 막대 위로 고양이가 점프할 수 있게 패널을 더 높이는 값입니다.
    private static let headroom: CGFloat = 32
    private static let floorY: CGFloat = 2
    /// 휴지통 입구선이 휴지통 아이콘 윗변보다 아래로 들어간 값입니다.
    private static let trashRimInset: CGFloat = 3
    /// 휴지통 안 고양이가 입구선 위로 내보이는 스프라이트 윗부분 높이(귀·이마·눈)입니다.
    private static let trashPeek: CGFloat = 10
    /// 움직이는 고양이가 있을 때의 갱신 간격입니다.
    private static let movingInterval: TimeInterval = 1.0 / 30
    /// 모든 고양이가 제자리(서기·앉기·자기·휴지통)일 때의 갱신 간격입니다.
    private static let restingInterval: TimeInterval = 1.0 / 8
    /// 동작 줄이기가 켜져 있을 때의 갱신 간격입니다.
    private static let reducedInterval: TimeInterval = 0.25

    private let store: TaskbarStore
    private var screens: [(model: ScreenModel, screen: NSScreen)] = []
    private var cats: [CGDirectDisplayID: CatScreen] = [:]
    private var timer: Timer?
    private var timerInterval: TimeInterval = 0
    /// 직전 틱에 움직인 고양이가 있었는지 나타냅니다.
    private var anyMoving = true
    /// 마지막으로 건 관찰의 번호입니다. 이전 관찰이 알려 온 변경은 무시합니다.
    private var trackingGeneration = 0

    init(store: TaskbarStore) {
        self.store = store
        store.onItemClick = { [weak self] id in
            guard let self else { return }
            // 클릭이 일어난 화면의 시뮬레이션에만 알립니다. 맞는 화면이 없으면 모든 화면에 알립니다.
            let clicked = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.displayID
            let targets = clicked.flatMap { cats[$0] }.map { [$0] } ?? Array(cats.values)
            for entry in targets { entry.box.sim.noteIconClick(id) }
        }
    }

    /// 연결된 화면과 그 화면의 막대 모델입니다. 화면 구성이 바뀔 때마다 다시 부릅니다.
    func attach(screens: [(model: ScreenModel, screen: NSScreen)]) {
        self.screens = screens
        track()
    }

    /// 설정과 막대 레이아웃이 바뀌면 `update()`를 다시 부릅니다.
    private func track() {
        trackingGeneration += 1
        let generation = trackingGeneration
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.trackingGeneration else { return }
                self.track()
            }
        }
    }

    private func update() {
        let settings = store.settings.settings
        let targets = settings.catsEnabled
            ? CatDisplays.targets(screens.map(\.screen), selected: settings.catDisplays) : []
        let targetIDs = Set(targets.compactMap(\.displayID))
        for id in cats.keys where !targetIDs.contains(id) {
            cats[id]?.close()
            cats[id] = nil
        }
        for (model, screen) in screens {
            guard let id = screen.displayID, targetIDs.contains(id) else { continue }
            guard let layout = model.layout, let world = makeWorld(model: model, screen: screen) else {
                cats[id]?.world = nil
                continue
            }
            let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                               height: layout.barHeight + Self.headroom)
            if let entry = cats[id] {
                if entry.box.sim.cats.count != settings.catCount { entry.box.sim.setCount(settings.catCount) }
                if entry.panel.frame != frame { entry.panel.setFrame(frame, display: false) }
                entry.world = world
            } else {
                let sim = CatSim(count: settings.catCount, world: world, rng: SystemRandomNumberGenerator())
                let entry = CatScreen(box: CatSimBox(sim: sim), frame: frame)
                entry.world = world
                cats[id] = entry
            }
        }
        scheduleTimer()
    }

    /// 고양이가 있으면 동작 줄이기와 움직임 여부에 맞는 간격으로 타이머를 돌리고, 없으면 멈춥니다.
    private func scheduleTimer(reduceMotion: Bool = Theme.reduceMotion) {
        let interval = cats.isEmpty ? 0
            : reduceMotion ? Self.reducedInterval
            : anyMoving ? Self.movingInterval : Self.restingInterval
        guard interval != timerInterval else { return }
        timer?.invalidate()
        timer = nil
        timerInterval = interval
        guard interval > 0 else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval / 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 캐시한 세계에 휴지통 상태와 동작 줄이기만 새로 넣어 시뮬레이션을 진행합니다.
    /// 걷기·달리기·점프 중이거나 위치가 바뀐 고양이가 있으면 움직이는 것으로 봅니다.
    private func tick() {
        let now = Date()
        let reduceMotion = Theme.reduceMotion
        let trashEmpty = store.trash.status == .empty
        var moving = false
        for entry in cats.values {
            guard var world = entry.world else { continue }
            world.trashEmpty = trashEmpty
            world.reduceMotion = reduceMotion
            entry.box.advance(to: now, world: world)
            var positions: [Int: CGPoint] = [:]
            for cat in entry.box.sim.cats {
                positions[cat.id] = cat.position
                if [.walk, .run, .jump].contains(cat.pose) || entry.lastPositions[cat.id] != cat.position {
                    moving = true
                }
            }
            entry.lastPositions = positions
            entry.view.render(looks(of: entry.box.sim, world: world))
        }
        anyMoving = moving
        scheduleTimer(reduceMotion: reduceMotion)
    }

    /// 고양이마다 그릴 모습입니다. 휴지통 안 고양이는 휴지통 가운데에서 스프라이트 윗부분 `trashPeek`만
    /// 입구선 위로 보이고, 입구선 아래는 잘립니다.
    private func looks(of sim: CatSim, world: CatWorld) -> [Int: CatLook] {
        let side = CGFloat(CatSprites.size)
        var result: [Int: CatLook] = [:]
        for cat in sim.cats {
            let frame = sim.frame(for: cat)
            guard let sheet = CatSprites.sheets[cat.coat], (0..<CatSprites.rows).contains(frame.row),
                  (0..<CatSprites.columns).contains(frame.column) else { continue }
            var origin = CGPoint(x: cat.position.x.rounded(), y: cat.position.y.rounded())
            var visible = CGRect(x: 0, y: 0, width: side, height: side)
            if cat.inTrash, let trash = world.trash {
                let rimY = trash.maxY - Self.trashRimInset
                origin = CGPoint(x: (trash.midX - side / 2).rounded(), y: (rimY + Self.trashPeek - side).rounded())
                visible = CGRect(x: 0, y: side - Self.trashPeek, width: side, height: Self.trashPeek)
            }
            result[cat.id] = CatLook(sheet: sheet, column: frame.column, row: frame.row, origin: origin,
                                     mirrored: cat.facingRight, visible: visible)
        }
        return result
    }

    /// 막대 레이아웃(위가 y=0)을 패널 좌표(아래가 y=0)의 세계로 바꿉니다.
    /// 아이콘 사각형은 버튼 가운데의 아이콘 크기 정사각형이고, 잘린 버튼은 뺍니다.
    private func makeWorld(model: ScreenModel, screen: NSScreen) -> CatWorld? {
        guard let layout = model.layout else { return nil }
        let side = layout.sizeClass == .compact ? DesignTokens.iconSizeCompact : DesignTokens.iconSize
        func iconRect(_ frame: CGRect) -> CGRect {
            CGRect(x: frame.midX - side / 2, y: layout.barHeight - frame.midY - side / 2, width: side, height: side)
        }
        var tops: [String: CGRect] = [:]
        for (index, item) in model.items.enumerated()
        where layout.buttonFrames.indices.contains(index) && !layout.isButtonClipped(at: index) {
            if tops[item.appID] == nil { tops[item.appID] = iconRect(layout.buttonFrames[index]) }
        }
        return CatWorld(
            barWidth: screen.frame.width, floorY: Self.floorY, iconTops: tops,
            trash: layout.trashFrame.isEmpty ? nil : iconRect(layout.trashFrame),
            trashEmpty: store.trash.status == .empty, reduceMotion: Theme.reduceMotion)
    }
}
