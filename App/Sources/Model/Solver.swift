import Foundation

/// 自動の解き手（テストで「うれしい・惜しい・怖い」の割合を確かめる。ヒントにも使う）
enum Solver {
    /// 朝に人が通る道（家から目的地までの近い道のつながり）
    static func neededCells(_ night: Night) -> [Cell] {
        let town = night.town
        var need = Set<Cell>()
        for h in town.houses {
            guard let g = town.goals[h.goal] else { continue }
            let doors = Set(town.doors(of: g))
            var best: [Cell]?
            for s in town.doors(of: h.cell) {
                if let p = town.path(from: s, to: doors), p.count < (best?.count ?? Int.max) { best = p }
            }
            for c in best ?? [] where !town.at(c).alwaysClear { need.insert(c) }
        }
        return need.sorted()
    }

    /// 救急車の道（呼び出しの家から病院まで）
    static func ambulanceCells(_ night: Night) -> [Cell] {
        let town = night.town
        guard town.houses.indices.contains(night.ambulance.house), let hospital = town.goals[.hospital] else { return [] }
        let doors = Set(town.doors(of: hospital))
        var best: [Cell]?
        for s in town.doors(of: town.houses[night.ambulance.house].cell) {
            if let p = town.path(from: s, to: doors), p.count < (best?.count ?? Int.max) { best = p }
        }
        return (best ?? []).filter { !town.at($0).alwaysClear }
    }

    enum Policy: Sendable, CaseIterable {
        /// 車庫から近い順
        case nearest
        /// 目的地（駅・学校・病院）から遠い順（町の外れから始めて、目的地の前で終える）
        case farFirst
        /// 遠い順＋吹きだまりはあと回し
        case farFirstDrift
    }

    /// 道順を作る。gas: 燃料が足りなくなる前に給油所へ寄る。ambulanceFirst: 先に救急車の道をかく
    static func route(_ night: Night, policy: Policy, gas: Bool, ambulanceFirst: Bool, rng: inout SeededRandom, randomPick: Bool = false) -> [Cell] {
        let town = night.town
        var todo = Set(neededCells(night))
        var first = ambulanceFirst ? Set(ambulanceCells(night)) : []
        let goalDoors = town.goals.values.flatMap { town.doors(of: $0) }
        let fromGoal = town.distances(from: goalDoors)
        var cur = town.depot
        var out = [cur]
        var fuel = night.tank
        var plowed = Set<Cell>()

        func cost(_ c: Cell) -> Int {
            let hill = town.at(c) == .hill ? 2 : 1
            return (plowed.contains(c) || town.at(c).alwaysClear ? Rules.driveFuel : Rules.plowFuel) * hill
        }
        func walk(_ path: [Cell]) {
            for c in path.dropFirst() {
                fuel -= cost(c)
                plowed.insert(c)
                todo.remove(c)
                first.remove(c)
                out.append(c)
                if town.at(c) == .gas { fuel = night.tank }
            }
            cur = path.last ?? cur
        }
        func pathCost(_ path: [Cell]) -> Int {
            var seen = plowed
            var total = 0
            for c in path.dropFirst() {
                let hill = town.at(c) == .hill ? 2 : 1
                total += (seen.contains(c) || town.at(c).alwaysClear ? Rules.driveFuel : Rules.plowFuel) * hill
                seen.insert(c)
            }
            return total
        }
        var guardCount = 0
        while !todo.isEmpty || !first.isEmpty {
            guardCount += 1
            if guardCount > 400 { break }
            let pool = first.isEmpty ? todo : first
            let d = town.distances(from: [cur])
            let target: Cell?
            if randomPick {
                // Set の並びは起動ごとに変わるので、距離が同じならマスの順で決める（毎回同じ道順にする）
                let sorted = pool.sorted { (d[town.idx($0)], $0) < (d[town.idx($1)], $1) }
                let k = min(sorted.count, 4)
                target = k == 0 ? nil : sorted[rng.int(0..<k)]
            } else {
                switch policy {
                case .nearest:
                    target = pool.min { (d[town.idx($0)], $0) < (d[town.idx($1)], $1) }
                case .farFirst, .farFirstDrift:
                    func score(_ c: Cell) -> Double {
                        var s = Double(fromGoal[town.idx(c)]) * 1.5 - Double(d[town.idx(c)])
                        if policy == .farFirstDrift { s -= (town.driftAt(c) - 1) * 12 }
                        return s
                    }
                    target = pool.max { (score($0), $1) < (score($1), $0) }
                }
            }
            guard let t = target, let path = town.path(from: cur, to: [t]) else { break }
            if gas, let station = town.gas.first {
                let need = pathCost(path)
                let back = town.path(from: t, to: Set(town.gas)).map { $0.count * Rules.plowFuel } ?? 0
                if fuel - need - back < 0, let toGas = town.path(from: cur, to: [station]), toGas.count > 1 {
                    walk(toGas)
                    continue
                }
            }
            walk(path)
        }
        return out
    }

    /// 給油せずに必要な道を近い順にまわる燃料（タンクの大きさを決める）
    static func tourFuel(_ night: Night) -> Int {
        var rng = SeededRandom(seed: 1)
        let r = route(night, policy: .nearest, gas: false, ambulanceFirst: false, rng: &rng)
        let town = night.town
        var seen = Set<Cell>()
        var total = 0
        for c in r.dropFirst() {
            let hill = town.at(c) == .hill ? 2 : 1
            total += (seen.contains(c) || town.at(c).alwaysClear ? Rules.driveFuel : Rules.plowFuel) * hill
            seen.insert(c)
        }
        return total
    }

    /// 上手な解き手：道順の作り方 × 出発の時刻を全部試して、いちばん良いもの
    static func best(_ night: Night) -> (plan: Plan, outcome: Outcome) {
        var rng = SeededRandom(seed: 7)
        var bestPlan = Plan.empty(night)
        var bestOutcome = Simulator.run(night, bestPlan)
        var bestScore = -1.0
        for policy in Policy.allCases {
            for amb in [false, true] {
                let r = route(night, policy: policy, gas: true, ambulanceFirst: amb, rng: &rng)
                // 出発の時刻は 30 分刻みで当たりをつけ、良かった時刻の前後 20 分を 10 分刻みで詰める
                var localBest = (score: -1.0, dep: 0)
                func tryDeparture(_ dep: Int) {
                    guard dep >= 0 && dep <= 360 else { return }
                    let plan = Plan(routes: [r], departures: [dep])
                    let o = Simulator.run(night, plan)
                    let score = o.share + (o.ambulanceMadeIt ? 0.12 : 0)
                    if score > localBest.score + 1e-9 { localBest = (score, dep) }
                    if score > bestScore + 1e-9 {
                        bestScore = score
                        bestPlan = plan
                        bestOutcome = o
                    }
                }
                for dep in stride(from: 0, through: 360, by: Rules.departureStep * 3) { tryDeparture(dep) }
                let center = localBest.dep
                for d in [-20, -10, 10, 20] { tryDeparture(center + d) }
            }
        }
        return (bestPlan, bestOutcome)
    }

    /// 考えずに 0:00 に出て、車庫から近い順にかく（給油はする）
    static func naive(_ night: Night) -> Plan {
        var rng = SeededRandom(seed: 3)
        return Plan(routes: [route(night, policy: .nearest, gas: true, ambulanceFirst: false, rng: &rng)], departures: [0])
    }

    /// 給油所に寄らずに、近いものからでたらめに道を引く
    static func randomNoGas(_ night: Night, seed: UInt64) -> Plan {
        var rng = SeededRandom(seed: seed)
        let r = route(night, policy: .nearest, gas: false, ambulanceFirst: false, rng: &rng, randomPick: true)
        return Plan(routes: [r], departures: [rng.int(0..<19) * Rules.departureStep])
    }
}
