import Foundation
import Testing
@testable import TaskbarCore

struct CatSimTests {
    private static let dt: TimeInterval = 1.0 / 30
    private static let icons: [String: CGRect] = [
        "a": CGRect(x: 100, y: 8, width: 32, height: 32),
        "b": CGRect(x: 300, y: 8, width: 32, height: 32),
        "c": CGRect(x: 500, y: 8, width: 32, height: 32),
    ]

    private func world(
        barWidth: CGFloat = 800,
        icons: [String: CGRect] = Self.icons,
        trashEmpty: Bool = false,
        reduceMotion: Bool = false
    ) -> CatWorld {
        CatWorld(
            barWidth: barWidth, floorY: 4, iconTops: icons,
            trash: CGRect(x: 700, y: 8, width: 32, height: 32),
            trashEmpty: trashEmpty, reduceMotion: reduceMotion
        )
    }

    private func makeSim(count: Int = 3, world: CatWorld, seed: UInt64 = 42) -> CatSim {
        CatSim(count: count, world: world, rng: SplitMix64(seed: seed))
    }

    /// 우다다가 일어날 때까지 같은 아이콘을 클릭합니다.
    private func triggerZoomies(_ sim: inout CatSim, on id: String) {
        let before = sim.zoomiesCount
        for _ in 0..<1000 where sim.zoomiesCount == before { sim.noteIconClick(id) }
        if sim.zoomiesCount == before { Issue.record("우다다가 일어나지 않았습니다") }
    }

    @Test func spawnsCountCatsWithDistinctCoats() {
        var sim = makeSim(count: 5, world: world())
        #expect(sim.cats.count == 5)
        #expect(sim.cats.map(\.coat) == Array(CatCoat.allCases.prefix(5)))
        let firstTwo = sim.cats.prefix(2).map(\.id)
        sim.setCount(2)
        #expect(sim.cats.map(\.id) == firstTwo)
    }

    @Test func catsStayInsideBar() {
        var w = world(trashEmpty: true)
        var sim = makeSim(count: 5, world: w)
        for _ in 0..<(60 * 30) {
            sim.step(dt: Self.dt, world: w)
            for cat in sim.cats { #expect((0...w.barWidth - 16).contains(cat.position.x)) }
        }
        w.barWidth = 400
        for _ in 0..<30 { sim.step(dt: Self.dt, world: w) }
        for cat in sim.cats { #expect((0...w.barWidth - 16).contains(cat.position.x)) }
    }

    @Test func jumpLandsOnIconTop() {
        let w = world()
        var sim = makeSim(world: w)
        var landed = false
        for _ in 0..<(180 * 30) where !landed {
            sim.step(dt: Self.dt, world: w)
            landed = sim.cats.contains { cat in
                w.iconTops.values.contains { rect in
                    cat.position.y == rect.maxY && (rect.minX...rect.maxX).contains(cat.position.x)
                }
            }
        }
        #expect(landed)
    }

    @Test func catOnRemovedIconFalls() throws {
        var w = world()
        var sim = makeSim(world: w)
        var found: (index: Int, id: String)?
        for _ in 0..<(180 * 30) where found == nil {
            sim.step(dt: Self.dt, world: w)
            for (i, cat) in sim.cats.enumerated() {
                if case .onIcon(let id, _) = cat.activity { found = (i, id) }
            }
        }
        let (index, id) = try #require(found)
        w.iconTops[id] = nil
        for _ in 0..<30 { sim.step(dt: Self.dt, world: w) }
        #expect(sim.cats[index].position.y == w.floorY)
    }

    @Test func trashOnlyWhenEmpty() throws {
        var w = world(trashEmpty: false)
        var sim = makeSim(world: w)
        for _ in 0..<(60 * 30) {
            sim.step(dt: Self.dt, world: w)
            #expect(!sim.cats.contains { $0.inTrash })
        }
        w.trashEmpty = true
        var entered = false
        for _ in 0..<(180 * 30) where !entered {
            sim.step(dt: Self.dt, world: w)
            entered = sim.cats.contains(where: \.inTrash)
        }
        #expect(entered)
        let trash = try #require(w.trash)
        let sleeper = sim.cats.first(where: \.inTrash)
        #expect(sleeper?.pose == .sleep)
        #expect(sleeper?.position == CGPoint(x: trash.midX - 8, y: trash.minY + 4))
        w.trashEmpty = false
        for _ in 0..<30 { sim.step(dt: Self.dt, world: w) }
        #expect(!sim.cats.contains { $0.inTrash })
    }

    @Test func atMostOneCatInTrash() throws {
        let w = world(trashEmpty: true)
        var sim = makeSim(count: 5, world: w)
        var sleeper: Int?
        for _ in 0..<(180 * 30) where sleeper == nil {
            sim.step(dt: Self.dt, world: w)
            #expect(sim.cats.filter(\.inTrash).count <= 1)
            sleeper = sim.cats.firstIndex(where: \.inTrash)
        }
        let index = try #require(sleeper)
        sim.setCount(index)
        sim.setCount(5)
        #expect(!sim.cats.contains { $0.inTrash })
        var reentered = false
        for _ in 0..<(600 * 30) where !reentered {
            sim.step(dt: Self.dt, world: w)
            #expect(sim.cats.filter(\.inTrash).count <= 1)
            reentered = sim.cats.contains(where: \.inTrash)
        }
        #expect(reentered)
    }

    /// 휴지통이 계속 비어 있는 채로 누군가 들어갈 때까지 진행합니다.
    private func runUntilInTrash(_ sim: inout CatSim, world w: CatWorld) {
        for _ in 0..<(300 * 30) where !sim.cats.contains(where: \.inTrash) {
            sim.step(dt: Self.dt, world: w)
        }
    }

    @Test func trashCatLeavesAfterStay() {
        let w = world(trashEmpty: true)
        var sim = makeSim(world: w)
        runUntilInTrash(&sim, world: w)
        let entered = sim.cats.contains(where: \.inTrash)
        #expect(entered)
        var left = false
        for _ in 0..<Int((60 + CatSim.jumpDuration + 1) * 30) where !left {
            sim.step(dt: Self.dt, world: w)
            left = !sim.cats.contains(where: \.inTrash)
        }
        #expect(left)
    }

    @Test func trashCooldownBlocksReentry() {
        let w = world(trashEmpty: true)
        var sim = makeSim(world: w)
        runUntilInTrash(&sim, world: w)
        #expect(sim.cats.contains { $0.inTrash })
        while sim.cats.contains(where: \.inTrash) { sim.step(dt: Self.dt, world: w) }
        for _ in 0..<(60 * 30) {
            sim.step(dt: Self.dt, world: w)
            #expect(!sim.cats.contains { $0.inTrash })
        }
    }

    @Test func trashCatLeavesStraightToFloorUnderReduceMotion() throws {
        var w = world(trashEmpty: true)
        var sim = makeSim(world: w)
        runUntilInTrash(&sim, world: w)
        #expect(sim.cats.contains { $0.inTrash })
        w.reduceMotion = true
        let trash = try #require(w.trash)
        for _ in 0..<(61 * 30) where sim.cats.contains(where: \.inTrash) {
            sim.step(dt: Self.dt, world: w)
        }
        #expect(!sim.cats.contains { $0.inTrash })
        #expect(sim.cats.allSatisfy { $0.position.y == w.floorY && $0.pose != .jump })
        #expect(sim.cats.allSatisfy { !trash.contains(CGPoint(x: $0.position.x + 8, y: $0.position.y)) })
    }

    @Test func zoomiesChanceRespected() {
        var sim = makeSim(world: world())
        for _ in 0..<2000 { sim.noteIconClick("b") }
        #expect((60...140).contains(sim.zoomiesCount))
    }

    @Test func zoomiesGatherAtIcon() {
        let w = world()
        var sim = makeSim(count: 5, world: w)
        for _ in 0..<(5 * 30) { sim.step(dt: Self.dt, world: w) }
        triggerZoomies(&sim, on: "c")
        let midX = Self.icons["c"]!.midX
        var ran = Set<Int>()
        var gathered = false
        for _ in 0..<(20 * 30) where !gathered {
            sim.step(dt: Self.dt, world: w)
            for cat in sim.cats where cat.pose == .run { ran.insert(cat.id) }
            gathered = sim.cats.allSatisfy { abs($0.position.x + 8 - midX) <= 24 }
        }
        #expect(gathered)
        #expect(ran == Set(sim.cats.map(\.id)))
    }

    @Test func zoomiesScatterAfterGathering() {
        let w = world()
        var sim = makeSim(count: 5, world: w)
        for _ in 0..<(5 * 30) { sim.step(dt: Self.dt, world: w) }
        triggerZoomies(&sim, on: "c")
        let midX = Self.icons["c"]!.midX
        var gathered = false
        for _ in 0..<(20 * 30) where !gathered {
            sim.step(dt: Self.dt, world: w)
            gathered = sim.cats.allSatisfy { abs($0.position.x + 8 - midX) <= 24 }
        }
        #expect(gathered)
        for _ in 0..<(15 * 30) { sim.step(dt: Self.dt, world: w) }
        #expect(!sim.cats.allSatisfy { abs($0.position.x + 8 - midX) <= 24 })
    }

    @Test func zoomiesRetarget() {
        let w = world()
        var sim = makeSim(count: 4, world: w)
        triggerZoomies(&sim, on: "a")
        for _ in 0..<30 { sim.step(dt: Self.dt, world: w) }
        triggerZoomies(&sim, on: "c")
        #expect(sim.cats.count == 4)
        let midX = Self.icons["c"]!.midX
        for cat in sim.cats {
            let target = cat.zoomTarget ?? -1000
            #expect(abs(target + 8 - midX) <= 24)
        }
        var gathered = false
        for _ in 0..<(20 * 30) where !gathered {
            sim.step(dt: Self.dt, world: w)
            gathered = sim.cats.allSatisfy { abs($0.position.x + 8 - midX) <= 24 }
        }
        #expect(gathered)
    }

    @Test func reduceMotionKeepsCatsStill() {
        let w = world(trashEmpty: true, reduceMotion: true)
        var sim = makeSim(count: 5, world: w)
        let xs = sim.cats.map(\.position.x)
        let calmPoses: Set<CatPose> = [.idle, .sit, .sleep]
        for frame in 0..<(30 * 30) {
            if frame % 10 == 0 { sim.noteIconClick("a") }
            sim.step(dt: Self.dt, world: w)
            #expect(sim.cats.map(\.position.x) == xs)
            #expect(sim.cats.allSatisfy { calmPoses.contains($0.pose) })
        }
        #expect(sim.zoomiesCount == 0)
    }

    @Test func frameMapping() {
        let sim = makeSim(world: world())
        func frame(
            _ pose: CatPose, _ t: TimeInterval, rising: Bool = false, remaining: TimeInterval? = nil,
            onIcon: Bool = false, inTrash: TimeInterval? = nil
        ) -> (column: Int, row: Int) {
            var cat = Cat(id: 0, coat: .brown, position: .zero)
            cat.pose = pose
            if let inTrash {
                cat.activity = .inTrash(inTrash)
            } else if let remaining {
                if onIcon {
                    cat.activity = .onIcon("a", remaining)
                } else {
                    cat.activity = pose == .sit ? .sit(remaining) : .sleep(remaining)
                }
            }
            cat.poseTime = t
            cat.rising = rising
            return sim.frame(for: cat)
        }
        #expect(frame(.idle, 5) == (0, 0))
        #expect(frame(.walk, 0) == (0, 0))
        #expect(frame(.walk, 0.13) == (1, 0))
        #expect(frame(.walk, 0.26) == (2, 0))
        #expect(frame(.walk, 0.38) == (0, 0))
        #expect(frame(.run, 0.07) == (1, 0))
        #expect(frame(.run, 0.13) == (2, 0))
        #expect(frame(.run, 0.19) == (0, 0))
        #expect(frame(.sit, 0, remaining: 5) == (0, 1))
        #expect(frame(.sit, 0.2, remaining: 5) == (1, 1))
        #expect(frame(.sit, 0.4, remaining: 5) == (2, 1))
        #expect(frame(.sit, 10, remaining: 5) == (2, 1))
        #expect(frame(.sit, 5, remaining: 0.5) == (2, 1))
        #expect(frame(.sit, 5, remaining: 0.3) == (1, 1))
        #expect(frame(.sit, 5, remaining: 0.1) == (0, 1))
        #expect(frame(.sit, 0.1, remaining: 0.4) == (2, 1))
        #expect(frame(.sit, 0, remaining: 5, onIcon: true) == (0, 1))
        #expect(frame(.sit, 10, remaining: 5, onIcon: true) == (2, 1))
        #expect(frame(.sit, 10, remaining: 0.3, onIcon: true) == (1, 1))
        #expect(frame(.sit, 10, remaining: 0.1, onIcon: true) == (0, 1))
        #expect(frame(.sleep, 0, remaining: 20) == (0, 2))
        #expect(frame(.sleep, 0.4, remaining: 20) == (0, 2))
        #expect(frame(.sleep, 0.5, remaining: 20) == (1, 2))
        #expect(frame(.sleep, 1.0, remaining: 20) == (2, 2))
        #expect(frame(.sleep, 1.5, remaining: 20) == (1, 2))
        #expect(frame(.sleep, 10, remaining: 0.4) == (0, 2))
        #expect(frame(.sleep, 10, inTrash: 30) == (2, 2))
        #expect(frame(.sleep, 10.5, inTrash: 30) == (1, 2))
        #expect(frame(.sleep, 10, inTrash: 0.4) == (0, 2))
        #expect(frame(.jump, 0, rising: true) == (0, 1))
        #expect(frame(.jump, 0, rising: false) == (1, 0))
    }
}
