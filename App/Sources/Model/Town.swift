import Foundation

/// マスの地面
enum Ground: Int, Codable, Sendable {
    /// 家・空き地・木のある区画（除雪車は入れない）
    case block
    /// 道
    case road
    /// 坂の道（燃料を 2 倍使う）
    case hill
    /// 車庫（除雪車が出る所。いつも除雪してある）
    case depot
    /// 給油所（寄ると満タン。いつも除雪してある）
    case gas
    /// 川・港の水
    case water

    var isRoad: Bool { self == .road || self == .hill || self == .depot || self == .gas }
    /// いつも通れる（自分で雪をかく所）
    var alwaysClear: Bool { self == .depot || self == .gas }
}

/// 朝に人が向かう所
enum Goal: Int, Codable, Sendable, CaseIterable {
    case station, school, hospital
}

/// 家（朝 7 時に人が出る）
struct House: Codable, Sendable, Equatable {
    let cell: Cell
    let people: Int
    let goal: Goal
    /// 屋根の色（0〜3）
    let roof: Int
}

/// 町の性格（地図の作り方が変わる）
enum TownStyle: Int, Codable, Sendable, CaseIterable {
    /// ふつうの住宅街
    case plain
    /// 坂の町（坂が多い）
    case hills
    /// 港町（下が海、道が少ない）
    case port
    /// 学園都市（学校へ行く人が多い）
    case campus
    /// 川の町（真ん中に川、橋でつながる）
    case river
}

/// 町（マス目の地図と、家・駅・学校・病院・車庫・給油所）
struct Town: Sendable, Equatable {
    static let cols = 9
    static let rows = 13

    let index: Int
    let style: TownStyle
    var ground: [Ground]
    var houses: [House]
    var goals: [Goal: Cell]
    var depot: Cell
    var gas: [Cell]
    /// 吹きだまり（雪の積もる速さの倍率。0.8 = 建物の陰、1.25 = 吹きさらし）
    var drift: [Double]
    /// 木・空き地（飾り。0 なし・1 木・2 空き地・3 公園）
    var decor: [Int]

    func inside(_ c: Cell) -> Bool { c.x >= 0 && c.y >= 0 && c.x < Town.cols && c.y < Town.rows }
    func idx(_ c: Cell) -> Int { c.y * Town.cols + c.x }
    func at(_ c: Cell) -> Ground { inside(c) ? ground[idx(c)] : .block }
    func isRoad(_ c: Cell) -> Bool { inside(c) && ground[idx(c)].isRoad }
    func driftAt(_ c: Cell) -> Double { inside(c) ? drift[idx(c)] : 1 }

    var allCells: [Cell] { (0..<Town.rows).flatMap { y in (0..<Town.cols).map { Cell($0, y) } } }
    var roadCells: [Cell] { allCells.filter { isRoad($0) } }

    func roadNeighbors(_ c: Cell) -> [Cell] { c.neighbors.filter { isRoad($0) } }

    /// 建物の前の道（建物から出入りできる道のマス）
    func doors(of c: Cell) -> [Cell] { roadNeighbors(c) }

    var totalPeople: Int { houses.reduce(0) { $0 + $1.people } }

    /// 道のマスどうしの距離（幅優先）。from から全部の道へ
    func distances(from starts: [Cell]) -> [Int] {
        var d = Array(repeating: Int.max, count: Town.cols * Town.rows)
        var queue: [Cell] = []
        for s in starts where isRoad(s) {
            d[idx(s)] = 0
            queue.append(s)
        }
        var head = 0
        while head < queue.count {
            let c = queue[head]
            head += 1
            for n in roadNeighbors(c) where d[idx(n)] == Int.max {
                d[idx(n)] = d[idx(c)] + 1
                queue.append(n)
            }
        }
        return d
    }

    /// いちばん近い道順（道のマスの並び。from と to を含む）
    func path(from: Cell, to targets: Set<Cell>) -> [Cell]? {
        if targets.contains(from) { return [from] }
        var prev: [Int: Cell] = [:]
        var seen = Set([from])
        var queue = [from]
        var head = 0
        while head < queue.count {
            let c = queue[head]
            head += 1
            for n in roadNeighbors(c) where !seen.contains(n) {
                seen.insert(n)
                prev[idx(n)] = c
                if targets.contains(n) {
                    var out = [n]
                    var cur = n
                    while let p = prev[idx(cur)] {
                        out.append(p)
                        cur = p
                    }
                    return out.reversed()
                }
                queue.append(n)
            }
        }
        return nil
    }
}

/// 町の名前（日本語・英語）。0〜19 は無料、20〜49 は Pro
enum TownNames {
    static let list: [(String, String)] = [
        ("ゆきの台", "Snowhill Heights"), ("こがらし町", "Windgust Town"), ("さかの上", "Upslope"), ("みなと町", "Harbor Town"),
        ("学園通り", "College Row"), ("かわべ町", "Riverside"), ("ほしぞら団地", "Starlight Estates"), ("しろかね町", "Silverton"),
        ("つららが丘", "Icicle Hill"), ("あかり坂", "Lantern Slope"), ("北の港", "North Pier"), ("ふゆ木立", "Winter Grove"),
        ("鐘の町", "Belltown"), ("こおり橋", "Frostbridge"), ("ゆげの湯町", "Steamy Springs"), ("みずうみ通り", "Lakeview Lane"),
        ("ひばり台", "Larkhill"), ("ともしび町", "Emberton"), ("ゆきだるま村", "Snowman Village"), ("あさひ町", "Sunrise Town"),
        ("きたかぜ坂", "Northwind Rise"), ("ふぶき野", "Blizzard Fields"), ("ろうそく町", "Candleford"), ("みかん坂", "Tangerine Hill"),
        ("時計台通り", "Clocktower Ave"), ("ひつじ雲町", "Fleecy Town"), ("こはる港", "Mildwinter Port"), ("ゆきうさぎ町", "Snowhare Town"),
        ("大学の丘", "University Hill"), ("いてぼし町", "Frozen Star"), ("きつね坂", "Fox Slope"), ("灯台の町", "Lighthouse Point"),
        ("たき火通り", "Bonfire Street"), ("ゆきあかり町", "Snowglow"), ("しずく川", "Dewbrook"), ("なないろ団地", "Rainbow Estates"),
        ("ゆきみ台", "Snowview"), ("市場の町", "Market Town"), ("かもめ港", "Gullport"), ("もみの木町", "Fir Hollow"),
        ("ふくろう坂", "Owl Rise"), ("あめ玉町", "Candy Town"), ("ちいさな駅", "Tiny Station"), ("しらかば通り", "Birch Lane"),
        ("ゆきどけ川", "Thawbrook"), ("にじ橋", "Rainbow Bridge"), ("てっぺん町", "Summit Town"), ("こもれび町", "Glimmerwood"),
        ("あけぼの台", "Daybreak Heights"), ("さいごの町", "Last Light"),
    ]

    static func name(_ i: Int) -> String {
        let n = list[((i % list.count) + list.count) % list.count]
        return tr(n.0, n.1)
    }
}

/// 町を作る（種から毎回同じ町）
enum TownMaker {
    static let freeTowns = 20
    static let allTowns = 50

    static func style(for index: Int) -> TownStyle {
        TownStyle.allCases[index % TownStyle.allCases.count]
    }

    static func make(index: Int) -> Town {
        var attempt: UInt64 = 0
        while true {
            if let t = tryMake(index: index, salt: attempt) { return t }
            attempt += 1
        }
    }

    private static func tryMake(index: Int, salt: UInt64) -> Town? {
        var rng = SeededRandom(seed: UInt64(index) &* 7919 &+ salt &* 104_729 &+ 11)
        let style = style(for: index)
        let w = Town.cols, h = Town.rows
        var ground = Array(repeating: Ground.block, count: w * h)
        func set(_ x: Int, _ y: Int, _ g: Ground) { if x >= 0, y >= 0, x < w, y < h { ground[y * w + x] = g } }
        func get(_ x: Int, _ y: Int) -> Ground { (x >= 0 && y >= 0 && x < w && y < h) ? ground[y * w + x] : .block }

        let colSets: [[Int]] = [[0, 4, 8], [0, 3, 8], [0, 5, 8], [1, 4, 7], [0, 4, 8]]
        let rowSets: [[Int]] = [[0, 3, 6, 9, 12], [0, 4, 8, 12], [1, 4, 7, 10], [0, 3, 7, 10, 12], [0, 3, 6, 9, 12]]
        var cols = colSets[rng.int(0..<colSets.count)]
        var rows = rowSets[rng.int(0..<rowSets.count)]
        if style == .port { rows = rows.filter { $0 <= 10 } }
        if style == .river { rows = [0, 3, 6, 9, 12].filter { $0 != 6 } }
        if cols.isEmpty { cols = [0, 4, 8] }

        for y in 0..<h { for x in cols { set(x, y, .road) } }
        for y in rows { for x in 0..<w { set(x, y, .road) } }
        // 路地（区画の真ん中を短く抜ける道）
        let alleys = rng.int(1..<4)
        for _ in 0..<alleys {
            let y = rng.int(1..<(h - 1))
            guard !rows.contains(y) else { continue }
            let pair = rng.int(0..<(cols.count - 1))
            for x in cols[pair]...cols[pair + 1] { set(x, y, .road) }
        }

        // 海・川
        if style == .port {
            for y in 11..<h { for x in 0..<w { set(x, y, .water) } }
            for x in cols where rng.unit() < 0.5 { set(x, 11, .road) }
        }
        if style == .river {
            for x in 0..<w where get(x, 6) != .road || !cols.contains(x) { set(x, 6, .water) }
            // 橋は 2 本だけ
            let bridges = Array(cols.shuffled(using: &rng).prefix(2))
            for x in cols where !bridges.contains(x) { set(x, 6, .water) }
            for x in bridges { set(x, 6, .road) }
        }

        // 交差点の間の区間をいくつか消す（つながりは保つ）
        let roadNow = (0..<(w * h)).filter { ground[$0] == .road }
        var removals = 0
        for _ in 0..<40 where removals < 4 {
            let i = roadNow[rng.int(0..<roadNow.count)]
            let c = Cell(i % w, i / w)
            guard ground[i] == .road else { continue }
            let deg = c.neighbors.filter { get($0.x, $0.y) == .road }.count
            guard deg == 2 else { continue }
            // 区間ごと消す
            var segment = [c]
            for dir in [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)] {
                var cur = Cell(c.x + dir.x, c.y + dir.y)
                while get(cur.x, cur.y) == .road && cur.neighbors.filter({ get($0.x, $0.y) == .road }).count == 2 {
                    segment.append(cur)
                    cur = Cell(cur.x + dir.x, cur.y + dir.y)
                }
            }
            guard segment.count <= 4 else { continue }
            var trial = ground
            for s in segment { trial[s.y * w + s.x] = .block }
            if connected(trial) {
                ground = trial
                removals += 1
            }
        }
        guard connected(ground) else { return nil }

        // 坂
        let hillShare: Double = style == .hills ? 0.32 : 0.08
        let hillCenter = Cell(rng.int(0..<w), rng.int(0..<h))
        for i in 0..<(w * h) where ground[i] == .road {
            let c = Cell(i % w, i / w)
            let near = abs(c.x - hillCenter.x) + abs(c.y - hillCenter.y) <= (style == .hills ? 5 : 2)
            if near && rng.unit() < hillShare * 2.2 { ground[i] = .hill }
        }

        // 建物を置ける区画（道に面している）
        func faces(_ c: Cell) -> Bool { c.neighbors.contains { get($0.x, $0.y).isRoad } }
        var lots = (0..<(w * h)).map { Cell($0 % w, $0 / w) }.filter { get($0.x, $0.y) == .block && faces($0) }
        lots.shuffle(using: &rng)
        guard lots.count >= 22 else { return nil }

        func farthest(from used: [Cell], among cand: [Cell], prefer: (Cell) -> Double = { _ in 0 }) -> Cell? {
            cand.max { a, b in
                let da = Double(used.map { abs($0.x - a.x) + abs($0.y - a.y) }.min() ?? 0) + prefer(a)
                let db = Double(used.map { abs($0.x - b.x) + abs($0.y - b.y) }.min() ?? 0) + prefer(b)
                return da < db
            }
        }
        // 車庫は上の端、駅は下のほう
        var used: [Cell] = []
        guard let depotLot = lots.filter({ $0.y <= 2 }).first ?? lots.first else { return nil }
        used.append(depotLot)
        lots.removeAll { $0 == depotLot }
        set(depotLot.x, depotLot.y, .depot)

        var goals: [Goal: Cell] = [:]
        let stationCand = lots.filter { $0.y >= (style == .port ? 8 : 9) }
        guard let station = farthest(from: used, among: stationCand.isEmpty ? lots : stationCand) else { return nil }
        goals[.station] = station
        used.append(station)
        lots.removeAll { $0 == station }
        for g in [Goal.school, .hospital] {
            guard let c = farthest(from: used, among: lots, prefer: { c in Double(-abs(c.x - 4)) * 0.3 }) else { return nil }
            goals[g] = c
            used.append(c)
            lots.removeAll { $0 == c }
        }
        // 給油所は町の真ん中あたりに 1 つ（Pro の町は 2 つのこともある）
        var gas: [Cell] = []
        let gasCount = index >= TownMaker.freeTowns && rng.unit() < 0.4 ? 2 : 1
        for _ in 0..<gasCount {
            let cand = lots.filter { abs($0.y - 6) <= 3 && !used.contains($0) }
            guard let g = (cand.isEmpty ? lots : cand).first else { return nil }
            gas.append(g)
            used.append(g)
            lots.removeAll { $0 == g }
            set(g.x, g.y, .gas)
        }

        // 家
        let houseCount = min(lots.count, 14 + rng.int(0..<4))
        var houses: [House] = []
        for c in lots.prefix(houseCount) {
            let r = rng.unit()
            let goal: Goal
            switch style {
            case .campus: goal = r < 0.35 ? .station : (r < 0.85 ? .school : .hospital)
            default: goal = r < 0.5 ? .station : (r < 0.8 ? .school : .hospital)
            }
            houses.append(House(cell: c, people: 2 + rng.int(0..<4), goal: goal, roof: rng.int(0..<4)))
        }
        let houseCells = Set(houses.map(\.cell))

        // 飾り（木・空き地・公園）
        var decor = Array(repeating: 0, count: w * h)
        for i in 0..<(w * h) where ground[i] == .block && !houseCells.contains(Cell(i % w, i / w)) && !goals.values.contains(Cell(i % w, i / w)) {
            let r = rng.unit()
            decor[i] = r < 0.45 ? 1 : (r < 0.75 ? 2 : 3)
        }

        // 吹きだまり：建物に挟まれた道は積もりにくく、吹きさらし（交差点・端・水辺・坂）は積もりやすい
        var drift = Array(repeating: 1.0, count: w * h)
        for i in 0..<(w * h) where ground[i].isRoad {
            let c = Cell(i % w, i / w)
            let built = c.neighbors.filter { houseCells.contains($0) || goals.values.contains($0) }.count
            let roads = c.neighbors.filter { get($0.x, $0.y).isRoad }.count
            let wet = c.neighbors.contains { get($0.x, $0.y) == .water }
            let edge = c.x == 0 || c.y == 0 || c.x == w - 1 || c.y == h - 1
            var f = 1.0
            if built >= 2 { f = 0.8 } else if roads >= 4 || wet || (edge && roads >= 3) || ground[i] == .hill { f = 1.25 }
            if rng.unit() < 0.12 { f = [0.8, 1.0, 1.25][rng.int(0..<3)] }
            drift[i] = ground[i].alwaysClear ? 1 : f
        }

        let town = Town(index: index, style: style, ground: ground, houses: houses, goals: goals,
                        depot: depotLot, gas: gas, drift: drift, decor: decor)
        // どの家も、雪がなければ目的地へ行けること
        for hs in town.houses {
            guard let goal = goals[hs.goal] else { return nil }
            let doors = Set(town.doors(of: goal))
            guard let start = town.doors(of: hs.cell).first, town.path(from: start, to: doors) != nil else { return nil }
        }
        return town
    }

    private static func connected(_ g: [Ground]) -> Bool {
        let w = Town.cols, h = Town.rows
        let roads = (0..<(w * h)).filter { g[$0].isRoad }
        guard let first = roads.first else { return false }
        var seen = Set([first])
        var stack = [first]
        while let i = stack.popLast() {
            let c = Cell(i % w, i / w)
            for n in c.neighbors where n.x >= 0 && n.y >= 0 && n.x < w && n.y < h {
                let j = n.y * w + n.x
                if g[j].isRoad && !seen.contains(j) {
                    seen.insert(j)
                    stack.append(j)
                }
            }
        }
        return seen.count == roads.count
    }
}
