import Foundation
import Testing
@testable import PlowDawn

/// 30 夜（2026-12-01〜30 の今夜の町）。うれしい・惜しい・怖いの割合はこの 30 夜で確かめる
private let nights: [Night] = (1...30).map { NightMaker.daily(String(format: "2026-12-%02d", $0)) }

struct TensionTests {
    /// うれしい：上手な道順（解き手）なら、朝に 9 割以上が着き、救急車も間に合う
    @Test func skilledRouteReachesNinetyPercent() {
        var perfect = 0
        for n in nights {
            let o = Solver.best(n).outcome
            #expect(o.share >= 0.9, "上手な道順で 9 割に届かない夜がある（町 \(n.town.index)）")
            if o.share >= 0.9 && o.ambulanceMadeIt { perfect += 1 }
        }
        #expect(perfect >= 28, "★3 が取れる夜が少ない: \(perfect)/30")
    }

    /// 考えずに 0:00 から近い順にかくと、着くのは平均で半分ほど（48〜65%）
    @Test func naiveEarlyRouteGetsAboutHalf() {
        let shares = nights.map { Simulator.run($0, Solver.naive($0)).share }
        let avg = shares.reduce(0, +) / Double(shares.count)
        #expect(avg >= 0.48 && avg <= 0.65, "0:00 から近い順の平均: \(avg)")
    }

    /// 惜しい：0〜2 時にかいた道の 6〜8 割は、朝 7 時にはまた埋まっている
    @Test func earlyClearedRoadsRefill() {
        var cleared = 0, buried = 0
        for n in nights {
            let o = Simulator.run(n, Solver.naive(n))
            for c in n.town.roadCells {
                guard let last = o.plowTimes[n.town.idx(c)].last, last <= 120 else { continue }
                cleared += 1
                if !o.walkable(c, at: Rules.dawn) { buried += 1 }
            }
        }
        let share = Double(buried) / Double(max(1, cleared))
        #expect(cleared > 100)
        #expect(share >= 0.6 && share <= 0.8, "0〜2 時にかいた道が朝に埋まる割合: \(share)")
    }

    /// 怖い：給油所に寄らずに道を引くと、2〜4 割で燃料が切れる
    @Test func skippingGasRunsOutSometimes() {
        var out = 0, total = 0
        for n in nights {
            for s in 0..<10 {
                total += 1
                if Simulator.run(n, Solver.randomNoGas(n, seed: UInt64(s))).fuelOut { out += 1 }
            }
        }
        let share = Double(out) / Double(total)
        #expect(share >= 0.2 && share <= 0.4, "燃料切れの割合: \(share)")
    }
}

struct RuleTests {
    let night = NightMaker.daily("2026-12-05")

    @Test func untouchedRoadsAreBuriedAtDawn() {
        let o = Simulator.run(night, Plan.empty(night))
        #expect(o.arrivedPeople == 0)
        #expect(!o.ambulanceMadeIt)
        for c in night.town.roadCells where !night.town.at(c).alwaysClear {
            #expect(!o.walkable(c, at: Rules.dawn))
        }
    }

    @Test func plowingCostsTimeAndFuelAndSnowComesBack() throws {
        let town = night.town
        let start = town.depot
        let next = try #require(town.roadNeighbors(start).first { !town.at($0).alwaysClear })
        let plan = Plan(routes: [[start, next]], departures: [300])
        let o = Simulator.run(night, plan)
        let step = try #require(o.trips[0].steps.first)
        #expect(step.plowed)
        #expect(step.minute == 300 + Rules.plowMinutes)
        let hill = town.at(next) == .hill ? 2 : 1
        #expect(step.fuel == night.tank - Rules.plowFuel * hill)
        #expect(o.snow(next, at: step.minute) == 0)
        #expect(o.snow(next, at: step.minute + 60) > 0)
        #expect(o.walkable(next, at: Rules.dawn) == (Double(Rules.dawn - step.minute) <= Double(night.holdMinutes(next))))
    }

    @Test func driftsRefillFaster() throws {
        let town = night.town
        let windy = try #require(town.roadCells.first { town.driftAt($0) > 1.1 })
        let sheltered = try #require(town.roadCells.first { town.driftAt($0) < 0.9 })
        #expect(night.holdMinutes(windy) < night.holdMinutes(sheltered))
    }

    @Test func plowStopsAtDawn() {
        var p = Solver.best(night).plan
        p.departures = [400]
        let o = Simulator.run(night, p)
        #expect(o.trips[0].stoppedAtDawn)
        #expect(o.trips[0].end <= Rules.dawn + Rules.refuelMinutes)
    }

    @Test func gasStationRefillsTheTank() throws {
        let town = night.town
        let gas = try #require(town.gas.first)
        let road = try #require(town.path(from: town.depot, to: [gas]))
        let o = Simulator.run(night, Plan(routes: [road], departures: [60]))
        let last = try #require(o.trips[0].steps.last)
        #expect(last.refuel)
        #expect(last.fuel == night.tank)
    }

    @Test func fuelOutStopsThePlow() {
        let town = night.town
        // 車庫の前を行ったり来たりして燃料を使い切る
        let a = town.depot
        let b = town.roadNeighbors(a).first { !town.at($0).alwaysClear } ?? a
        let route = [a] + (0..<400).map { $0 % 2 == 0 ? b : a }
        let o = Simulator.run(night, Plan(routes: [route], departures: [0]))
        #expect(o.trips[0].fuelOut || o.trips[0].stoppedAtDawn)
    }

    @Test func starsNeedTheAmbulanceForThree() {
        #expect(Scoring.stars(share: 1.0, ambulance: false) == 2)
        #expect(Scoring.stars(share: 0.92, ambulance: true) == 3)
        #expect(Scoring.stars(share: 0.6, ambulance: true) == 1)
        #expect(Scoring.stars(share: 0.3, ambulance: true) == 0)
    }

    @Test func sameDaySameTown() {
        #expect(NightMaker.daily("2026-12-24") == NightMaker.daily("2026-12-24"))
        #expect(NightMaker.daily("2026-12-24").town.index < TownMaker.freeTowns)
    }

    @Test func everyTownIsPlayable() {
        for i in 0..<TownMaker.allTowns {
            let t = TownMaker.make(index: i)
            #expect(t.houses.count >= 10, "町 \(i) の家が少ない")
            #expect(t.goals.count == 3)
            #expect(t.isRoad(t.depot) && !t.gas.isEmpty)
            for h in t.houses {
                let goal = t.goals[h.goal]!
                let start = t.doors(of: h.cell).first!
                #expect(t.path(from: start, to: Set(t.doors(of: goal))) != nil, "町 \(i) で目的地へ行けない家")
            }
        }
    }

    @Test func walkersFollowOnlyClearRoads() throws {
        let o = Solver.best(night).outcome
        for (h, ok) in zip(night.town.houses, o.arrivedHouses) {
            let path = o.walkPath(h)
            #expect((path != nil) == ok)
            for c in path ?? [] { #expect(o.walkable(c, at: Rules.dawn)) }
        }
    }
}

@MainActor
struct DrawingTests {
    @Test func tracingAddsAdjacentRoadsAndBacktrackRemoves() throws {
        let model = AppModel(persists: false)
        model.soundOn = false
        let n = NightMaker.daily("2026-12-05")
        model.start(n, run: .town(0))
        let town = n.town
        let a = try #require(town.roadNeighbors(town.depot).first)
        model.touch(a)
        #expect(model.route == [town.depot, a])
        let b = try #require(town.roadNeighbors(a).first { $0 != town.depot })
        model.touch(b)
        #expect(model.route.count == 3)
        model.touch(a)
        #expect(model.route == [town.depot, a])
        // 道でないマスは足さない
        if let block = town.allCells.first(where: { !town.isRoad($0) && $0.isNext(to: a) }) {
            model.touch(block)
            #expect(model.route == [town.depot, a])
        }
    }

    @Test func departureStaysInsideTheNight() {
        let model = AppModel(persists: false)
        model.soundOn = false
        model.start(NightMaker.daily("2026-12-05"), run: .town(0))
        for _ in 0..<30 { model.shiftDeparture(-30) }
        #expect(model.departure == 0)
        for _ in 0..<30 { model.shiftDeparture(30) }
        #expect(model.departure == 360)
    }

    @Test func hintPlacesPartOfAGoodRoute() async {
        let model = AppModel(persists: false)
        model.soundOn = false
        model.start(NightMaker.daily("2026-12-05"), run: .town(0))
        await model.prepareHint()
        model.hint()
        #expect(model.route.count > 2)
        #expect(model.route.first == model.night.town.depot)
    }
}

struct ProgressTests {
    @Test func dailyStreakAndRecords() {
        var s = SaveData()
        var r = NightResult(arrived: 40, total: 44, ambulance: true, fuelOut: false, town: 3, kind: .daily("2026-12-02"), counts: true)
        s.record(&r, today: "2026-12-02", yesterday: "2026-12-01")
        #expect(s.streak == 1)
        #expect(s.townStars[3] == 3)
        #expect(s.peopleTotal == 40)
        var r2 = NightResult(arrived: 20, total: 44, ambulance: false, fuelOut: false, town: 4, kind: .daily("2026-12-03"), counts: true)
        s.record(&r2, today: "2026-12-03", yesterday: "2026-12-02")
        #expect(s.streak == 2)
        s.refreshStreak(today: "2026-12-06", yesterday: "2026-12-05")
        #expect(s.streak == 0)
        #expect(s.bestStreak == 2)
    }

    @Test func replayDoesNotCountTwice() {
        var s = SaveData()
        var r = NightResult(arrived: 10, total: 44, ambulance: false, fuelOut: false, town: 3, kind: .daily("2026-12-02"), counts: true)
        s.record(&r, today: "2026-12-02", yesterday: "2026-12-01")
        var again = NightResult(arrived: 44, total: 44, ambulance: true, fuelOut: false, town: 3, kind: .daily("2026-12-02"), counts: false)
        s.record(&again, today: "2026-12-02", yesterday: "2026-12-01")
        #expect(s.peopleTotal == 10)
        #expect(s.days["2026-12-02"]?.stars == 0)
        #expect(s.townStars[3] == 3)
    }

    @Test func shareTextHidesTheRoute() {
        let r = NightResult(arrived: 3, total: 5, ambulance: true, fuelOut: false, town: 1, kind: .daily("2026-12-02"), counts: true, houses: [true, false, true])
        let text = ShareText.make(r, day: "2026-12-02", townName: "x")
        #expect(text.contains("🟧⬜️🟧"))
        #expect(text.contains("60%"))
    }
}
