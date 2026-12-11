import Foundation

/// 고양이가 사는 작업표시줄 세계입니다. 좌표는 패널 아래쪽이 y=0인 AppKit 방향입니다.
public struct CatWorld: Sendable {
    public var barWidth: CGFloat
    /// 고양이가 서는 바닥의 y입니다.
    public var floorY: CGFloat
    /// 버튼 ID별 아이콘 사각형입니다. 고양이가 올라서는 윗면은 `maxY`입니다.
    public var iconTops: [String: CGRect]
    public var trash: CGRect?
    public var trashEmpty: Bool
    public var reduceMotion: Bool

    public init(
        barWidth: CGFloat, floorY: CGFloat, iconTops: [String: CGRect],
        trash: CGRect?, trashEmpty: Bool, reduceMotion: Bool
    ) {
        self.barWidth = barWidth
        self.floorY = floorY
        self.iconTops = iconTops
        self.trash = trash
        self.trashEmpty = trashEmpty
        self.reduceMotion = reduceMotion
    }
}

public enum CatPose: Sendable, Equatable {
    case idle, walk, run, sit, sleep, jump
}

public struct Cat: Sendable, Identifiable {
    public let id: Int
    public let coat: CatCoat
    /// 16×16 스프라이트의 왼쪽 아래 모서리입니다. 아이콘·휴지통 가운데에 설 때는 `midX - 8`입니다.
    public internal(set) var position: CGPoint
    public internal(set) var facingRight = true
    public internal(set) var pose: CatPose = .idle {
        didSet { if pose != oldValue { poseTime = 0 } }
    }
    public internal(set) var inTrash = false

    var activity: Activity = .idle(0)
    /// 현재 포즈를 유지한 시간입니다. 프레임 계산에 씁니다.
    var poseTime: TimeInterval = 0
    /// 점프·낙하 중 올라가는 중인지 나타냅니다.
    var rising = false
    /// 우다다로 달려갈 x입니다. 우다다에 참여하지 않으면 nil입니다.
    var zoomTarget: CGFloat?

    init(id: Int, coat: CatCoat, position: CGPoint) {
        self.id = id
        self.coat = coat
        self.position = position
    }

    var claimsTrash: Bool {
        switch activity {
        case .approachTrash, .inTrash: true
        case .jump(let jump): jump.landing == .trash
        default: false
        }
    }
}

/// 고양이 한 마리의 행동 상태입니다. 시간 값은 남은 시간입니다.
enum Activity: Sendable {
    case idle(TimeInterval)
    case sit(TimeInterval)
    case sleep(TimeInterval)
    case gathered(TimeInterval)
    case walk(to: CGFloat)
    case approachIcon(String)
    case approachTrash
    case onIcon(String, TimeInterval)
    case jump(Jump)
    case fall(vy: CGFloat)
    case inTrash(TimeInterval)
    case run
}

struct Jump: Sendable {
    enum Landing: Sendable, Equatable { case floor, icon(String), trash }
    var from: CGPoint
    var to: CGPoint
    var elapsed: TimeInterval = 0
    var landing: Landing
}

/// 시드로 만드는 작은 난수 생성기입니다.
struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// 작업표시줄 고양이들의 순수 시뮬레이션입니다. 그리기는 하지 않습니다.
public struct CatSim: Sendable {
    public static let zoomiesChance = 0.05

    static let sprite: CGFloat = 16
    static let walkSpeed: CGFloat = 20
    static let runSpeed: CGFloat = 90
    static let jumpDuration: TimeInterval = 0.45
    static let jumpPeak: CGFloat = 14
    static let gravity: CGFloat = 600
    static let idleTime = 1.0...4.0
    static let sitTime = 3.0...8.0
    static let sleepTime = 10.0...30.0
    static let iconStayTime = 3.0...10.0
    static let trashStayTime = 20.0...60.0
    static let trashCooldown = 60.0...180.0
    static let gatherWait: TimeInterval = 3
    static let gatherSpread: CGFloat = 16
    static let approachGap: CGFloat = 24
    static let sitFPS = 6.0
    static let sitRiseTime: TimeInterval = 0.5
    static let sleepEdgeTime: TimeInterval = 0.5
    static let sleepFPS = 2.0

    public private(set) var cats: [Cat] = []
    /// 지금까지 일어난 우다다 횟수입니다.
    private(set) var zoomiesCount = 0
    private var world: CatWorld
    private var rng: SplitMix64
    private var nextID = 0
    /// 휴지통 고양이가 나온 뒤, 어떤 고양이도 휴지통을 고르지 않는 남은 시간입니다.
    private var trashCooldownRemaining: TimeInterval = 0

    public init(count: Int, world: CatWorld, rng: some RandomNumberGenerator) {
        var source = rng
        self.rng = SplitMix64(seed: source.next())
        self.world = world
        setCount(count)
    }

    /// 마릿수를 맞춥니다. 줄일 때는 뒤에서부터 지우고, 늘릴 때는 바닥에 새로 놓습니다.
    public mutating func setCount(_ n: Int) {
        let target = max(0, n)
        if cats.count > target {
            if cats[target...].contains(where: \.inTrash) { startTrashCooldown() }
            cats.removeLast(cats.count - target)
        }
        while cats.count < target {
            let coat = CatCoat.allCases[cats.count % CatCoat.allCases.count]
            let x = CGFloat.random(in: 0...maxX, using: &rng)
            var cat = Cat(id: nextID, coat: coat, position: CGPoint(x: x, y: world.floorY))
            cat.facingRight = Bool.random(using: &rng)
            cat.activity = .idle(random(Self.idleTime))
            nextID += 1
            cats.append(cat)
        }
    }

    public mutating func step(dt: TimeInterval, world: CatWorld) {
        self.world = world
        trashCooldownRemaining = max(0, trashCooldownRemaining - dt)
        for i in cats.indices {
            var cat = cats[i]
            advance(&cat, index: i, dt: dt)
            cat.position.x = min(max(cat.position.x, 0), maxX)
            cat.poseTime += dt
            cats[i] = cat
        }
    }

    /// 아이콘 클릭마다 `zoomiesChance` 확률로 우다다를 일으킵니다.
    /// 우다다가 이미 진행 중이면 모든 고양이의 목표를 새 아이콘으로 바꿉니다.
    public mutating func noteIconClick(_ id: String) {
        guard !world.reduceMotion, let rect = world.iconTops[id] else { return }
        guard Double.random(in: 0..<1, using: &rng) < Self.zoomiesChance else { return }
        zoomiesCount += 1
        for i in cats.indices {
            var cat = cats[i]
            let offset = CGFloat.random(in: -Self.gatherSpread...Self.gatherSpread, using: &rng)
            cat.zoomTarget = clampX(rect.midX - Self.sprite / 2 + offset)
            if cat.inTrash || cat.position.y > world.floorY {
                if cat.inTrash { startTrashCooldown() }
                startFall(&cat)
            } else {
                cat.activity = .run
                cat.pose = .run
            }
            cats[i] = cat
        }
    }

    /// 포즈와 포즈 유지 시간으로 시트의 (열, 행)을 고릅니다.
    public func frame(for cat: Cat) -> (column: Int, row: Int) {
        switch cat.pose {
        case .idle: (0, 0)
        case .walk: (Int(cat.poseTime * 8) % 3, 0)
        case .run: (Int(cat.poseTime * 16) % 3, 0)
        case .sit: (sitColumn(for: cat), 1)
        case .sleep: (sleepColumn(for: cat), 2)
        case .jump: cat.rising ? (0, 1) : (1, 0)
        }
    }

    /// 앉기는 열 0→1→2로 내려가 유지하다가, 남은 시간이 `sitRiseTime` 이하가 되면 2→1→0으로 일어납니다.
    private func sitColumn(for cat: Cat) -> Int {
        let remaining: TimeInterval? = switch cat.activity {
        case .sit(let t), .onIcon(_, let t): t
        default: nil
        }
        if let remaining, remaining <= Self.sitRiseTime {
            return max(2 - Int((Self.sitRiseTime - remaining) * Self.sitFPS), 0)
        }
        return min(Int(cat.poseTime * Self.sitFPS), 2)
    }

    /// 잠자기는 열 0으로 시작해 열 1·2를 번갈아 보여 주고, 깨기 직전에 열 0으로 돌아옵니다.
    private func sleepColumn(for cat: Cat) -> Int {
        let remaining: TimeInterval? = switch cat.activity {
        case .sleep(let t), .inTrash(let t): t
        default: nil
        }
        if let remaining, remaining <= Self.sleepEdgeTime { return 0 }
        guard cat.poseTime >= Self.sleepEdgeTime else { return 0 }
        return 1 + Int((cat.poseTime - Self.sleepEdgeTime) * Self.sleepFPS) % 2
    }

    // MARK: - 상태 기계

    private mutating func advance(_ cat: inout Cat, index: Int, dt: TimeInterval) {
        if world.reduceMotion { calm(&cat) }
        switch cat.activity {
        case .idle(let t): countDown(&cat, t, dt, index: index) { .idle($0) }
        case .sit(let t): countDown(&cat, t, dt, index: index) { .sit($0) }
        case .sleep(let t): countDown(&cat, t, dt, index: index) { .sleep($0) }
        case .gathered(let t):
            let stillRunning = cats.indices.contains { $0 != index && cats[$0].zoomTarget != nil }
            if !stillRunning {
                if t - dt > 0 {
                    cat.activity = .gathered(t - dt)
                } else {
                    cat.activity = .walk(to: CGFloat.random(in: 0...maxX, using: &rng))
                    cat.pose = .walk
                }
            }
        case .walk(let x):
            cat.position.y = world.floorY
            if move(&cat, to: x, speed: Self.walkSpeed, dt: dt) { startIdle(&cat) }
        case .approachIcon(let id):
            guard let rect = world.iconTops[id] else { return startIdle(&cat) }
            cat.position.y = world.floorY
            if move(&cat, to: besideX(rect, cat), speed: Self.walkSpeed, dt: dt) {
                startJump(&cat, to: CGPoint(x: rect.midX - Self.sprite / 2, y: rect.maxY), landing: .icon(id))
            }
        case .approachTrash:
            guard let trash = availableTrash else { return startIdle(&cat) }
            cat.position.y = world.floorY
            if move(&cat, to: besideX(trash, cat), speed: Self.walkSpeed, dt: dt) {
                startJump(&cat, to: trashSpot(trash), landing: .trash)
            }
        case .onIcon(let id, let t):
            guard let rect = world.iconTops[id],
                  (rect.minX...rect.maxX).contains(cat.position.x + Self.sprite / 2)
            else { return startFall(&cat) }
            cat.position.y = rect.maxY
            if t - dt > 0 {
                cat.activity = .onIcon(id, t - dt)
            } else if world.reduceMotion {
                cat.activity = .onIcon(id, random(Self.iconStayTime))
            } else {
                startJump(&cat, to: CGPoint(x: hopDownX(cat), y: world.floorY), landing: .floor)
            }
        case .jump(var jump):
            jump.elapsed += dt
            updateJump(&cat, jump)
            if jump.elapsed >= Self.jumpDuration { land(&cat, jump.landing, index: index) }
        case .fall(let vy):
            let speed = vy - Self.gravity * CGFloat(dt)
            cat.position.y += speed * CGFloat(dt)
            cat.activity = .fall(vy: speed)
            if cat.position.y <= world.floorY {
                cat.position.y = world.floorY
                chooseNext(&cat, index: index)
            }
        case .inTrash(let t):
            guard let trash = availableTrash, t - dt > 0 else {
                return leaveTrash(&cat, index: index)
            }
            cat.position = trashSpot(trash)
            cat.pose = .sleep
            cat.activity = .inTrash(t - dt)
        case .run:
            guard let target = cat.zoomTarget else { return chooseNext(&cat, index: index) }
            cat.position.y = world.floorY
            if move(&cat, to: target, speed: Self.runSpeed, dt: dt) {
                cat.zoomTarget = nil
                cat.activity = .gathered(Self.gatherWait)
                cat.pose = .idle
            }
        }
    }

    /// 동작 줄이기에서는 가로 이동과 점프를 멈춥니다.
    private mutating func calm(_ cat: inout Cat) {
        cat.zoomTarget = nil
        switch cat.activity {
        case .walk, .approachIcon, .approachTrash, .run: startIdle(&cat)
        case .jump: startFall(&cat)
        default: break
        }
    }

    private mutating func countDown(
        _ cat: inout Cat, _ t: TimeInterval, _ dt: TimeInterval, index: Int,
        _ make: (TimeInterval) -> Activity
    ) {
        if t - dt > 0 { cat.activity = make(t - dt) } else { chooseNext(&cat, index: index) }
    }

    private enum Choice { case idle, walk, sit, sleep, icon, trash }

    /// 바닥에 선 고양이의 다음 행동을 RNG로 고릅니다.
    private mutating func chooseNext(_ cat: inout Cat, index: Int) {
        if cat.zoomTarget != nil, !world.reduceMotion {
            cat.activity = .run
            cat.pose = .run
            return
        }
        var choices: [(Choice, Double)] = [(.idle, 1), (.sit, 1), (.sleep, 1)]
        if !world.reduceMotion {
            choices += [(.walk, 3)]
            if !world.iconTops.isEmpty { choices.append((.icon, 2.5)) }
            if availableTrash != nil, trashCooldownRemaining <= 0, !cats.indices.contains(where: { $0 != index && cats[$0].claimsTrash }) {
                choices.append((.trash, 2))
            }
        }
        var roll = Double.random(in: 0..<choices.reduce(0) { $0 + $1.1 }, using: &rng)
        let choice = choices.first { roll -= $0.1; return roll < 0 }?.0 ?? .idle
        switch choice {
        case .idle: startIdle(&cat)
        case .sit:
            cat.activity = .sit(random(Self.sitTime))
            cat.pose = .sit
        case .sleep:
            cat.activity = .sleep(random(Self.sleepTime))
            cat.pose = .sleep
        case .walk:
            cat.activity = .walk(to: CGFloat.random(in: 0...maxX, using: &rng))
            cat.pose = .walk
        case .icon:
            let ids = world.iconTops.keys.sorted()
            cat.activity = .approachIcon(ids[Int.random(in: 0..<ids.count, using: &rng)])
            cat.pose = .walk
        case .trash:
            cat.activity = .approachTrash
            cat.pose = .walk
        }
    }

    private mutating func land(_ cat: inout Cat, _ landing: Jump.Landing, index: Int) {
        switch landing {
        case .floor:
            cat.position.y = world.floorY
            chooseNext(&cat, index: index)
        case .icon(let id):
            guard let rect = world.iconTops[id],
                  (rect.minX...rect.maxX).contains(cat.position.x + Self.sprite / 2)
            else { return startFall(&cat) }
            cat.position.y = rect.maxY
            cat.activity = .onIcon(id, random(Self.iconStayTime))
            cat.pose = .sit
        case .trash:
            let taken = cats.indices.contains { $0 != index && cats[$0].inTrash }
            guard let trash = availableTrash, !taken else { return startFall(&cat) }
            cat.position = trashSpot(trash)
            cat.inTrash = true
            cat.activity = .inTrash(random(Self.trashStayTime))
            cat.pose = .sleep
        }
    }

    /// 휴지통에서 나옵니다. 동작 줄이기에서는 옆 바닥으로 바로 옮기고, 아니면 바닥으로 점프합니다.
    private mutating func leaveTrash(_ cat: inout Cat, index: Int) {
        startTrashCooldown()
        cat.inTrash = false
        let floor = CGPoint(x: hopDownX(cat), y: world.floorY)
        if world.reduceMotion {
            cat.position = floor
            chooseNext(&cat, index: index)
        } else {
            startJump(&cat, to: floor, landing: .floor)
        }
    }

    private mutating func startTrashCooldown() {
        trashCooldownRemaining = random(Self.trashCooldown)
    }

    private mutating func startIdle(_ cat: inout Cat) {
        cat.activity = .idle(random(Self.idleTime))
        cat.pose = .idle
    }

    private func startFall(_ cat: inout Cat) {
        cat.inTrash = false
        cat.rising = false
        cat.activity = .fall(vy: 0)
        cat.pose = world.reduceMotion ? .idle : .jump
    }

    private func startJump(_ cat: inout Cat, to: CGPoint, landing: Jump.Landing) {
        if to.x != cat.position.x { cat.facingRight = to.x > cat.position.x }
        cat.activity = .jump(Jump(from: cat.position, to: to, landing: landing))
        cat.pose = .jump
        cat.rising = true
    }

    /// 최고점이 출발·도착 중 높은 쪽 + 14pt인 포물선으로 위치를 정합니다.
    private func updateJump(_ cat: inout Cat, _ jump: Jump) {
        let s = CGFloat(min(jump.elapsed / Self.jumpDuration, 1))
        let peak = max(jump.from.y, jump.to.y) + Self.jumpPeak
        let r0 = (peak - jump.from.y).squareRoot()
        let r1 = (peak - jump.to.y).squareRoot()
        let apex = r0 / (r0 + r1)
        let d = s - apex
        cat.position.x = jump.from.x + (jump.to.x - jump.from.x) * s
        cat.position.y = s >= 1 ? jump.to.y : peak - (r0 + r1) * (r0 + r1) * d * d
        cat.rising = s < apex
        cat.activity = .jump(jump)
    }

    /// 목표 x로 다가갑니다. 도착하면 true입니다.
    private func move(_ cat: inout Cat, to x: CGFloat, speed: CGFloat, dt: TimeInterval) -> Bool {
        let dx = clampX(x) - cat.position.x
        let stride = speed * CGFloat(dt)
        guard abs(dx) > stride else {
            cat.position.x += dx
            return true
        }
        cat.facingRight = dx > 0
        cat.position.x += dx > 0 ? stride : -stride
        return false
    }

    private var maxX: CGFloat { max(0, world.barWidth - Self.sprite) }

    private func clampX(_ x: CGFloat) -> CGFloat { min(max(x, 0), maxX) }

    private var availableTrash: CGRect? { world.trashEmpty ? world.trash : nil }

    private func trashSpot(_ trash: CGRect) -> CGPoint {
        CGPoint(x: trash.midX - Self.sprite / 2, y: trash.minY + 4)
    }

    /// 대상 옆, 고양이가 있는 쪽으로 24pt 떨어진 도약 지점입니다.
    private func besideX(_ rect: CGRect, _ cat: Cat) -> CGFloat {
        let center = rect.midX - Self.sprite / 2
        return clampX(cat.position.x < center ? center - Self.approachGap : center + Self.approachGap)
    }

    /// 높은 곳에서 바라보는 쪽으로 24pt 떨어진 착지 지점입니다.
    private func hopDownX(_ cat: Cat) -> CGFloat {
        clampX(cat.position.x + (cat.facingRight ? Self.approachGap : -Self.approachGap))
    }

    private mutating func random(_ range: ClosedRange<Double>) -> TimeInterval {
        Double.random(in: range, using: &rng)
    }
}
