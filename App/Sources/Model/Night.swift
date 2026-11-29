import Foundation

/// 雪と除雪の決まり（数字はここだけで決める。テストで「うれしい・惜しい・怖い」の割合を確かめた値）
enum Rules {
    /// 夜 0:00 から朝 7:00 まで（分）
    static let dawn = 420
    /// 0:00 の雪（cm）。もう宵から降っている
    static let startSnow = 12.0
    /// これ以下なら人が歩ける（cm）
    static let walkable = 11.5
    /// これ以下なら除雪車はかかずに走れる（cm）
    static let light = 3.0
    /// 1 マスかく時間・走る時間（分）
    static let plowMinutes = 5
    static let driveMinutes = 2
    /// 給油にかかる時間（分）
    static let refuelMinutes = 15
    /// 燃料：かく 2・走る 1。坂は 2 倍
    static let plowFuel = 2
    static let driveFuel = 1
    /// 出発の時刻の刻み（分）
    static let departureStep = 10
}

/// 救急車の呼び出し（夜中に 1 回。その時刻に、家から病院まで通れれば間に合う）
struct Ambulance: Sendable, Equatable {
    let house: Int
    let minute: Int
}

/// 1 晩の問題（町＋その夜の雪）
struct Night: Sendable, Equatable {
    let town: Town
    /// 雪の降る速さ（cm / 時）
    let rate: Double
    /// 燃料タンク
    let tank: Int
    let ambulance: Ambulance
    let seed: UInt64

    /// 0:00 から minute 分までに、一度もかいていないマスの雪
    func freshSnow(_ c: Cell, at minute: Int) -> Double {
        Rules.startSnow + rate * town.driftAt(c) * Double(minute) / 60
    }

    /// かいてから elapsed 分たったマスの雪
    func reSnow(_ c: Cell, elapsed: Int) -> Double {
        rate * town.driftAt(c) * Double(max(0, elapsed)) / 60
    }

    /// このマスをかいたあと、人が歩ける雪のままでいられる時間（分）
    func holdMinutes(_ c: Cell) -> Int {
        Int(Rules.walkable / (rate * town.driftAt(c)) * 60)
    }
}

/// 夜を作る（日付の種・町の番号から）
enum NightMaker {
    /// タンク＝必要な道を近い順にまわる燃料 × この倍率
    /// 1.25 で、給油所に寄らずに引いた道順の約 3 割が燃料切れになる（テストで確かめる）
    static let tankShare = 1.25

    static func make(town index: Int, seed: UInt64, relaxed: Bool = false) -> Night {
        let town = TownMaker.make(index: index)
        var rng = SeededRandom(seed: seed ^ 0x5eed)
        let rate = (relaxed ? 1.3 : 1.8) + rng.unit() * (relaxed ? 0.2 : 0.5)
        // 救急車：駅・学校・病院から遠めの家から、2:30〜4:00 のどこかで
        let hospital = town.goals[.hospital] ?? Cell(4, 6)
        let far = town.houses.indices.sorted {
            let a = town.houses[$0].cell, b = town.houses[$1].cell
            return abs(a.x - hospital.x) + abs(a.y - hospital.y) > abs(b.x - hospital.x) + abs(b.y - hospital.y)
        }
        let pick = far.prefix(5)
        let house = pick.isEmpty ? 0 : pick[pick.startIndex + rng.int(0..<pick.count)]
        let minute = 150 + rng.int(0..<10) * 10
        let draft = Night(town: town, rate: rate, tank: 999, ambulance: Ambulance(house: house, minute: minute), seed: seed)
        // タンクは「必要な道を近い順に 1 回まわる」燃料の 1.25 倍：寄り道や引き直しが多いと足りなくなる
        let need = Solver.tourFuel(draft)
        let tank = max(30, Int((Double(need) * (relaxed ? 1.4 : tankShare)).rounded()))
        // 上手な道順なら 9 割＋救急車に届く夜にする（届かなければ雪を少し弱める）
        var night = Night(town: town, rate: rate, tank: tank, ambulance: draft.ambulance, seed: seed)
        var tries = 0
        while tries < 6 {
            let o = Solver.best(night).outcome
            if o.share >= 0.9 && o.ambulanceMadeIt { break }
            night = Night(town: town, rate: max(1.2, night.rate - 0.12), tank: tank + 4 * (tries + 1), ambulance: draft.ambulance, seed: seed)
            tries += 1
        }
        return night
    }

    /// 毎日の町（同じ日はみんな同じ。無料の町から選ぶ）
    static func daily(_ day: String) -> Night {
        let seed = Days.seed("plow-" + day)
        return make(town: dailyTown(day), seed: seed)
    }

    /// その日の町の番号だけ（一覧に名前を出すとき。夜を作るより軽い）
    static func dailyTown(_ day: String) -> Int {
        Int(Days.seed("plow-" + day) % UInt64(TownMaker.freeTowns))
    }

    /// 解き手を通さない、見た目だけの夜（起動直後の仮の地図・町の一覧の小さな地図）
    static func sketch(town index: Int) -> Night {
        Night(town: TownMaker.make(index: index), rate: 2, tank: 100, ambulance: Ambulance(house: 0, minute: 999), seed: 0)
    }
}

/// 除雪車の道順と出発の時刻（Pro は 2 台）
struct Plan: Sendable, Equatable {
    var routes: [[Cell]]
    var departures: [Int]

    static func empty(_ night: Night, plows: Int = 1) -> Plan {
        Plan(routes: Array(repeating: [night.town.depot], count: plows), departures: Array(repeating: 120, count: plows))
    }
}

/// 除雪車が 1 マス進んだ記録
struct PlowStep: Sendable, Equatable {
    let cell: Cell
    /// そのマスに着いた（かき終えた）時刻
    let minute: Int
    let fuel: Int
    let plowed: Bool
    let refuel: Bool
}

/// 1 台の走り
struct Trip: Sendable, Equatable {
    var steps: [PlowStep] = []
    var fuelOut = false
    var stoppedAtDawn = false
    var end: Int = 0
    /// 引いた道順のうち、走れたマスの数
    var done: Int { steps.count }
}

/// 夜の結果
struct Outcome: Sendable, Equatable {
    let night: Night
    let trips: [Trip]
    /// マスごとの、かいた時刻の並び
    let plowTimes: [[Int]]

    func snow(_ c: Cell, at minute: Int) -> Double {
        let town = night.town
        guard town.inside(c) else { return 0 }
        if town.at(c).alwaysClear { return 0 }
        let times = plowTimes[town.idx(c)]
        if let last = times.last(where: { $0 <= minute }) { return night.reSnow(c, elapsed: minute - last) }
        return night.freshSnow(c, at: minute)
    }

    func walkable(_ c: Cell, at minute: Int) -> Bool { night.town.isRoad(c) && snow(c, at: minute) <= Rules.walkable }

    /// 人が歩ける道のつながり（同じ番号なら行き来できる）
    func components(at minute: Int) -> [Int] {
        let town = night.town
        var label = Array(repeating: -1, count: Town.cols * Town.rows)
        var next = 0
        for c in town.roadCells where label[town.idx(c)] < 0 && walkable(c, at: minute) {
            var stack = [c]
            label[town.idx(c)] = next
            while let cur = stack.popLast() {
                for n in town.roadNeighbors(cur) where label[town.idx(n)] < 0 && walkable(n, at: minute) {
                    label[town.idx(n)] = next
                    stack.append(n)
                }
            }
            next += 1
        }
        return label
    }

    func reaches(from a: Cell, to b: Cell, at minute: Int, labels: [Int]? = nil) -> Bool {
        let town = night.town
        let l = labels ?? components(at: minute)
        let from = Set(town.doors(of: a).map { l[town.idx($0)] }.filter { $0 >= 0 })
        return town.doors(of: b).contains { from.contains(l[town.idx($0)]) }
    }

    /// 朝 7 時に目的地へ着ける家
    var arrivedHouses: [Bool] {
        let town = night.town
        let labels = components(at: Rules.dawn)
        return town.houses.map { h in
            guard let g = town.goals[h.goal] else { return false }
            return reaches(from: h.cell, to: g, at: Rules.dawn, labels: labels)
        }
    }

    var arrivedPeople: Int {
        zip(night.town.houses, arrivedHouses).reduce(0) { $0 + ($1.1 ? $1.0.people : 0) }
    }

    var share: Double { Double(arrivedPeople) / Double(max(1, night.town.totalPeople)) }

    var ambulanceMadeIt: Bool {
        let town = night.town
        guard town.houses.indices.contains(night.ambulance.house), let hospital = town.goals[.hospital] else { return false }
        return reaches(from: town.houses[night.ambulance.house].cell, to: hospital, at: night.ambulance.minute)
    }

    var fuelOut: Bool { trips.contains { $0.fuelOut } }

    /// 星：半分で 1、4 分の 3 で 2、9 割＋救急車で 3
    var stars: Int { Scoring.stars(share: share, ambulance: ambulanceMadeIt) }
}

enum Scoring {
    static func stars(share: Double, ambulance: Bool) -> Int {
        if share >= 0.9 && ambulance { return 3 }
        if share >= 0.75 { return 2 }
        if share >= 0.5 { return 1 }
        return 0
    }
}

/// 道順を走らせる（2 台なら時刻の順に交互に進める）
enum Simulator {
    static func run(_ night: Night, _ plan: Plan) -> Outcome {
        let town = night.town
        var plowTimes = Array(repeating: [Int](), count: Town.cols * Town.rows)
        var trips = Array(repeating: Trip(), count: plan.routes.count)
        var clock = plan.departures.map { max(0, min(Rules.dawn, $0)) }
        var fuel = Array(repeating: night.tank, count: plan.routes.count)
        var pos = Array(repeating: 0, count: plan.routes.count)
        var active = Set(plan.routes.indices.filter { plan.routes[$0].count > 1 })
        for i in plan.routes.indices { trips[i].end = clock[i] }

        func snowNow(_ c: Cell, _ minute: Int) -> Double {
            if town.at(c).alwaysClear { return 0 }
            if let last = plowTimes[town.idx(c)].last(where: { $0 <= minute }) { return night.reSnow(c, elapsed: minute - last) }
            return night.freshSnow(c, at: minute)
        }

        while let i = active.min(by: { clock[$0] < clock[$1] || (clock[$0] == clock[$1] && $0 < $1) }) {
            let route = plan.routes[i]
            let from = route[pos[i]]
            guard pos[i] + 1 < route.count else { active.remove(i); continue }
            let to = route[pos[i] + 1]
            guard to.isNext(to: from), town.isRoad(to) else { active.remove(i); continue }
            let deep = snowNow(to, clock[i]) > Rules.light
            let hill = town.at(to) == .hill ? 2 : 1
            let cost = (deep ? Rules.plowFuel : Rules.driveFuel) * hill
            if fuel[i] < cost {
                trips[i].fuelOut = true
                active.remove(i)
                continue
            }
            let arrive = clock[i] + (deep ? Rules.plowMinutes : Rules.driveMinutes)
            if arrive > Rules.dawn {
                trips[i].stoppedAtDawn = true
                active.remove(i)
                continue
            }
            fuel[i] -= cost
            clock[i] = arrive
            if !town.at(to).alwaysClear {
                plowTimes[town.idx(to)].append(arrive)
                plowTimes[town.idx(to)].sort()
            }
            var refuel = false
            if town.at(to) == .gas {
                refuel = true
                fuel[i] = night.tank
                clock[i] += Rules.refuelMinutes
            }
            trips[i].steps.append(PlowStep(cell: to, minute: arrive, fuel: fuel[i], plowed: deep, refuel: refuel))
            trips[i].end = clock[i]
            pos[i] += 1
        }
        return Outcome(night: night, trips: trips, plowTimes: plowTimes)
    }
}

extension Outcome {
    /// 朝、家から目的地まで歩く道（歩けるマスだけを通る。行けなければ nil）
    func walkPath(_ house: House) -> [Cell]? {
        let town = night.town
        guard let goal = town.goals[house.goal] else { return nil }
        let targets = Set(town.doors(of: goal))
        var best: [Cell]?
        for s in town.doors(of: house.cell) where walkable(s, at: Rules.dawn) {
            var prev: [Cell: Cell] = [:]
            var seen = Set([s])
            var queue = [s]
            var head = 0
            var found: Cell?
            while head < queue.count, found == nil {
                let c = queue[head]
                head += 1
                if targets.contains(c) { found = c; break }
                for n in town.roadNeighbors(c) where !seen.contains(n) && walkable(n, at: Rules.dawn) {
                    seen.insert(n)
                    prev[n] = c
                    queue.append(n)
                }
            }
            if let f = found {
                var out = [f]
                var cur = f
                while let p = prev[cur] { out.append(p); cur = p }
                let path = Array(out.reversed())
                if path.count < (best?.count ?? Int.max) { best = path }
            }
        }
        return best
    }

    /// 除雪車のいる所（早回しの時刻で。マスの間はなめらかに）
    func plowPosition(_ trip: Int, route: [Cell], departure: Int, at minute: Double) -> (x: Double, y: Double, moving: Bool) {
        guard trips.indices.contains(trip), let start = route.first else { return (0, 0, false) }
        let steps = trips[trip].steps
        var prevCell = start
        var prevTime = Double(departure)
        for s in steps {
            let t = Double(s.minute)
            if minute < t {
                let span = max(1, t - prevTime)
                let k = max(0, min(1, (minute - prevTime) / span))
                let moving = minute >= prevTime
                return (Double(prevCell.x) + Double(s.cell.x - prevCell.x) * (moving ? k : 0),
                        Double(prevCell.y) + Double(s.cell.y - prevCell.y) * (moving ? k : 0), moving)
            }
            prevCell = s.cell
            prevTime = t + (s.refuel ? Double(Rules.refuelMinutes) : 0)
        }
        return (Double(prevCell.x), Double(prevCell.y), false)
    }
}
