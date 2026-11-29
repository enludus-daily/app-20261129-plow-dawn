import Foundation
import Observation
import SwiftUI

enum Screen: Equatable { case home, play }

enum Sheet: String, Identifiable {
    case result, towns, days, settings, paywall, howto
    var id: String { rawValue }
}

/// 夜の進み方
enum Phase: Equatable {
    /// 道順を引いている
    case plan
    /// 除雪車が走っている（早回し）
    case running
    /// 朝 7 時。人が歩き出す
    case morning
    /// 結果を見ている・見終わった
    case done
}

/// 地図の上に浮かぶ文字
struct Pop: Identifiable, Equatable {
    let id = UUID()
    var cell: Cell
    var text: String
    var good: Bool
}

@MainActor
@Observable
final class AppModel {
    // 保存
    var save: SaveData
    private let persists: Bool
    var onboarded: Bool { didSet { if persists { UserDefaults.standard.set(onboarded, forKey: "onboarded") } } }
    var soundOn: Bool { didSet { if persists { UserDefaults.standard.set(soundOn, forKey: "soundOn") } } }
    var hapticsOn: Bool { didSet { if persists { UserDefaults.standard.set(hapticsOn, forKey: "hapticsOn") } } }
    /// のんびり（Pro）：雪が弱く、燃料が多い
    var relaxed: Bool { didSet { if persists { UserDefaults.standard.set(relaxed, forKey: "relaxed") } } }

    // 画面
    var screen: Screen = .home
    var activeSheet: Sheet?
    var onboardingPage = 0
    /// 撮影中（動きを止める）
    var still = false
    /// UI テスト：雪を止め、早回しを短く・こまを少なくする（描き直しが多いと XCUITest が待ち続けるため）
    var calm = false
    var reduceMotion = false
    var now: Date
    var lastPaywallDay: String?

    // 課金
    let purchases: PurchaseStore
    var isPro = false
    var forcePro = false

    // 夜
    var run: RunKind = .town(0)
    var night: Night
    var plan: Plan
    /// いま引いている除雪車（0 = 1 号車、1 = 2 号車）
    var plow = 0
    var preview: Outcome
    var phase: Phase = .plan
    /// 早回しの時刻（分）
    var minute: Double = 0
    /// 朝の人の歩み（0〜1）
    var walk: Double = 0
    /// 朝に歩く道（家ごと）
    var walkPaths: [[Cell]?] = []
    var result: NightResult?
    var pops: [Pop] = []
    var banner: String?
    var ambulanceShown = false
    var stroking = false
    @ObservationIgnored private var playTask: Task<Void, Never>?

    // 手応えの合図（README の表）
    var pressTick = 0
    var stepTick = 0
    var warnTick = 0
    var goodTick = 0
    var perfectTick = 0
    var dawnTick = 0

    let calendar = Calendar.current

    init(persists: Bool = true, now: Date = Date()) {
        self.persists = persists
        self.now = now
        let d = UserDefaults.standard
        if persists, let data = d.data(forKey: "save.v1"), let s = try? JSONDecoder().decode(SaveData.self, from: data) {
            save = s
        } else {
            save = SaveData()
        }
        onboarded = persists ? d.bool(forKey: "onboarded") : false
        soundOn = persists ? (d.object(forKey: "soundOn") as? Bool ?? true) : true
        hapticsOn = persists ? (d.object(forKey: "hapticsOn") as? Bool ?? true) : true
        relaxed = persists ? d.bool(forKey: "relaxed") : false
        let bundle = Bundle.main.bundleIdentifier ?? "com.enludus.daily.022"
        purchases = PurchaseStore(productIDs: [ProductID.pro(bundleID: bundle)], proProductIDs: [ProductID.pro(bundleID: bundle)])
        let n = NightMaker.sketch(town: 0)
        night = n
        plan = Plan.empty(n)
        preview = Simulator.run(n, Plan.empty(n))
    }

    // MARK: 日付・権利

    var today: String { Days.key(now, calendar: calendar) }
    var yesterday: String { Days.offset(now, days: -1, calendar: calendar) }
    var pro: Bool { isPro || forcePro }
    func syncPro() { isPro = purchases.entitlements.isPro }

    func persist() {
        guard persists, let data = try? JSONEncoder().encode(save) else { return }
        UserDefaults.standard.set(data, forKey: "save.v1")
    }

    @ObservationIgnored private var cache: [String: Night] = [:]

    func dailyNight(_ day: String) -> Night {
        if let n = cache["d" + day] { return n }
        let n = NightMaker.daily(day)
        cache["d" + day] = n
        return n
    }

    func townNight(_ index: Int) -> Night {
        let key = "t\(index)\(relaxed && pro ? "r" : "")"
        if let n = cache[key] { return n }
        let n = NightMaker.make(town: index, seed: UInt64(index) &* 31 &+ 900, relaxed: relaxed && pro)
        cache[key] = n
        return n
    }

    var todayNight: Night { dailyNight(today) }

    /// 今夜の町（裏で作り終えたら入る。作っている間、画面は仮の地図を出す）
    var todayReady: Night?
    /// 上手な道順（ヒント用）。夜ごとに裏で 1 回だけ解く
    @ObservationIgnored private var bestCache: [String: Plan] = [:]
    @ObservationIgnored private var solving: Set<String> = []

    private func key(_ n: Night) -> String { "\(n.town.index)-\(n.seed)-\(n.rate)-\(n.tank)" }

    /// 起動したら、今夜の町とその解き手を裏で用意する（主の処理を止めない）
    func warmUp() {
        // UI テストでは裏で解かない（CPU を取り合って XCUITest の判定が遅れるため。必要なときにその場で解く）
        guard !calm else { return }
        let day = today
        if let n = cache["d" + day] {
            todayReady = n
            solveInBackground(n)
            return
        }
        Task.detached(priority: .userInitiated) { [weak self] in
            let n = NightMaker.daily(day)
            let best = Solver.best(n).plan
            await self?.store(day: day, night: n, best: best)
        }
    }

    private func store(day: String, night n: Night, best: Plan) {
        if cache["d" + day] == nil { cache["d" + day] = n }
        bestCache[key(n)] = best
        if day == today { todayReady = cache["d" + day] }
    }

    private func solveInBackground(_ n: Night) {
        guard !calm else { return }
        let k = key(n)
        guard bestCache[k] == nil, !solving.contains(k) else { return }
        solving.insert(k)
        Task.detached(priority: .userInitiated) { [weak self] in
            let best = Solver.best(n).plan
            await self?.storeBest(k, best)
        }
    }

    private func storeBest(_ k: String, _ best: Plan) {
        bestCache[k] = best
        solving.remove(k)
        if hintWaiting && key(night) == k { hintWaiting = false; hint() }
    }

    @ObservationIgnored private var hintWaiting = false

    /// 今の夜の上手な道順を、裏で解き終えるまで待つ（テスト用）
    func prepareHint() async {
        let n = night
        let best = await Task.detached { Solver.best(n).plan }.value
        bestCache[key(n)] = best
    }
    var playedToday: Bool { save.days[today] != nil }
    func unlocked(_ town: Int) -> Bool { town < TownMaker.freeTowns || pro }

    // MARK: 夜を始める

    func startDaily() { start(dailyNight(today), run: .daily(today)) }

    func startTown(_ index: Int) {
        guard unlocked(index) else { openPaywall(); return }
        start(townNight(index), run: .town(index))
    }

    func startPast(_ day: String) {
        guard pro else { openPaywall(); return }
        start(dailyNight(day), run: .past(day))
    }

    func start(_ n: Night, run kind: RunKind) {
        playTask?.cancel()
        night = n
        run = kind
        plan = Plan.empty(n, plows: pro ? 2 : 1)
        if pro { plan.departures = [120, 120] }
        plow = 0
        phase = .plan
        minute = 0
        walk = 0
        result = nil
        pops = []
        banner = nil
        ambulanceShown = false
        hintWaiting = false
        refreshPreview()
        solveInBackground(n)
        activeSheet = nil
        screen = .play
        press()
    }

    func quit() {
        playTask?.cancel()
        phase = .plan
        screen = .home
        press()
    }

    // MARK: 道順を引く

    var route: [Cell] { plan.routes.indices.contains(plow) ? plan.routes[plow] : [night.town.depot] }

    func choosePlow(_ i: Int) {
        guard i < plan.routes.count else { return }
        plow = i
        press()
    }

    func beginStroke() { stroking = true }
    func endStroke() { stroking = false; refreshPreview() }

    /// 指が触れたマス。最後のマスの隣の道なら足す。1 つ前のマスに戻ったら消す
    func touch(_ c: Cell) {
        guard phase == .plan, plan.routes.indices.contains(plow) else { return }
        var r = plan.routes[plow]
        guard let last = r.last, c != last else { return }
        if r.count >= 2 && r[r.count - 2] == c {
            r.removeLast()
        } else if c.isNext(to: last) && night.town.isRoad(c) {
            guard r.count < 260 else { return }
            r.append(c)
        } else if (c.x == last.x || c.y == last.y), abs(c.x - last.x) + abs(c.y - last.y) <= 3 {
            // 指が速くてマスを飛ばしたとき：まっすぐの道ならあいだを埋める
            let dx = (c.x - last.x).signum(), dy = (c.y - last.y).signum()
            var cur = last
            var add: [Cell] = []
            while cur != c {
                cur = Cell(cur.x + dx, cur.y + dy)
                guard night.town.isRoad(cur) else { return }
                add.append(cur)
            }
            guard r.count + add.count < 260 else { return }
            r.append(contentsOf: add)
        } else {
            return
        }
        plan.routes[plow] = r
        refreshPreview()
        stepTick += 1
        SoundBox.shared.play(.tick, on: soundOn)
    }

    func undo() {
        guard phase == .plan, route.count > 1 else { return }
        plan.routes[plow].removeLast(min(5, route.count - 1))
        refreshPreview()
        press()
    }

    func clear() {
        guard phase == .plan else { return }
        plan.routes[plow] = [night.town.depot]
        refreshPreview()
        press()
    }

    /// ヒント：上手な道順の最初の 4 割と、出発の時刻を置く（1 晩に何度でも。星は減らない）
    func hint() {
        guard phase == .plan else { return }
        if bestCache[key(night)] == nil && (calm || still) {
            // UI テスト・撮影は待たずに解く（流れを毎回同じにする）
            bestCache[key(night)] = Solver.best(night).plan
        }
        guard let best = bestCache[key(night)] else {
            // まだ解いている：解き終えたらヒントを出す
            hintWaiting = true
            banner = tr("ヒントを考えています…", "Working out a hint…")
            solveInBackground(night)
            return
        }
        let r = best.routes[0]
        plan.routes[plow] = Array(r.prefix(max(2, r.count * 2 / 5)))
        plan.departures[plow] = best.departures[0]
        refreshPreview()
        banner = trf("ヒント：%@ に出て、町の外れから。続きは自分で", "Hint: leave at %@ and start from the edge. The rest is yours", Clock.text(best.departures[0]))
        press()
        guard !still else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.phase == .plan { self?.banner = nil }
        }
    }

    func shiftDeparture(_ delta: Int) {
        guard phase == .plan else { return }
        let v = plan.departures[plow] + delta
        plan.departures[plow] = max(0, min(360, v))
        refreshPreview()
        press()
    }

    var departure: Int { plan.departures.indices.contains(plow) ? plan.departures[plow] : 0 }

    func refreshPreview() {
        preview = Simulator.run(night, plan)
    }

    /// 道順のマスのうち、朝 7 時に歩ける雪のままのもの（引いている間の色分け）
    func routeHolds(_ index: Int) -> Bool {
        guard preview.trips.indices.contains(plow) else { return false }
        let steps = preview.trips[plow].steps
        guard index > 0, index - 1 < steps.count else { return false }
        return preview.walkable(steps[index - 1].cell, at: Rules.dawn)
    }

    /// 走れたマスの数（燃料切れ・夜明けで止まる所）
    var reachable: Int { preview.trips.indices.contains(plow) ? preview.trips[plow].done : 0 }

    var hasRoute: Bool { plan.routes.contains { $0.count > 1 } }

    // MARK: 出動（早回し）

    func deploy() {
        guard phase == .plan, hasRoute else { return }
        refreshPreview()
        save.tutorialDone = true
        phase = .running
        let start = Double(plan.departures.enumerated().filter { plan.routes[$0.offset].count > 1 }.map(\.element).min() ?? 0)
        minute = start
        ambulanceShown = false
        SoundBox.shared.play(.engine, on: soundOn)
        press()
        playTask?.cancel()
        playTask = Task { [weak self] in await self?.play(from: start) }
    }

    /// 走る：夜を約 9 秒で。救急車の呼び出し・燃料切れ・給油をその場で知らせる
    private func play(from start: Double) async {
        let total = Double(Rules.dawn) - start
        let seconds = calm ? 8.0 : (reduceMotion ? 3.0 : 9.0)
        let frames = Int(seconds * (calm ? 4 : 30))
        if calm {
            // UI テスト：画面を止めたまま待つ（描き直し続けると XCUITest が「押せない」と判断するため）
            minute = start + total / 2
            try? await Task.sleep(for: .seconds(1.5))
            if Task.isCancelled { return }
            await morning()
            return
        }
        var refuelSeen = Set<Int>()
        var fuelOutSeen = Set<Int>()
        for f in 0...frames {
            if Task.isCancelled { return }
            minute = start + total * Double(f) / Double(frames)
            let m = Int(minute)
            if !ambulanceShown && m >= night.ambulance.minute {
                ambulanceShown = true
                let ok = preview.reaches(from: night.town.houses[night.ambulance.house].cell, to: night.town.goals[.hospital] ?? night.town.depot, at: night.ambulance.minute)
                banner = ok ? tr("救急車が通れた！", "The ambulance got through!") : tr("救急車が雪で通れない…", "The ambulance is stuck in snow…")
                if ok { goodTick += 1 } else { warnTick += 1 }
                SoundBox.shared.play(ok ? .siren : .stuck, on: soundOn)
                pop(night.town.houses[night.ambulance.house].cell, ok ? "🚑✓" : "🚑✗", ok)
            }
            for (i, trip) in preview.trips.enumerated() {
                for (k, s) in trip.steps.enumerated() where s.refuel && s.minute <= m && !refuelSeen.contains(i * 1000 + k) {
                    refuelSeen.insert(i * 1000 + k)
                    pop(s.cell, tr("満タン", "Full"), true)
                    SoundBox.shared.play(.refuel, on: soundOn)
                }
                if trip.fuelOut && !fuelOutSeen.contains(i) && m >= trip.end {
                    fuelOutSeen.insert(i)
                    warnTick += 1
                    banner = tr("燃料切れ！ 除雪車が止まった", "Out of fuel! The plow stopped")
                    pop(trip.steps.last?.cell ?? night.town.depot, tr("燃料切れ", "Empty"), false)
                    SoundBox.shared.play(.stuck, on: soundOn)
                }
            }
            try? await Task.sleep(for: .milliseconds(calm ? 250 : 33))
        }
        await morning()
    }

    /// 朝 7 時：空が明けて、人が歩き出す
    private func morning() async {
        walkPaths = night.town.houses.map { preview.walkPath($0) }
        phase = .morning
        minute = Double(Rules.dawn)
        banner = nil
        dawnTick += 1
        SoundBox.shared.play(.dawn, on: soundOn)
        let frames = reduceMotion || calm ? 1 : 75
        for f in 0...frames {
            if Task.isCancelled { return }
            walk = Double(f) / Double(frames)
            try? await Task.sleep(for: .milliseconds(33))
        }
        finish()
    }

    func skip() {
        guard phase == .running || phase == .morning else { return }
        playTask?.cancel()
        walkPaths = night.town.houses.map { preview.walkPath($0) }
        minute = Double(Rules.dawn)
        walk = 1
        phase = .morning
        finish()
    }

    private func finish() {
        let o = preview
        var r = NightResult(arrived: o.arrivedPeople, total: night.town.totalPeople, ambulance: o.ambulanceMadeIt,
                            fuelOut: o.fuelOut, town: night.town.index, kind: run, counts: false, houses: o.arrivedHouses)
        if let day = run.day { r.counts = save.days[day] == nil } else { r.counts = true }
        save.record(&r, today: today, yesterday: yesterday)
        result = r
        phase = .done
        if r.stars == 3 { perfectTick += 1; SoundBox.shared.play(.perfect, on: soundOn) } else if r.stars > 0 { goodTick += 1; SoundBox.shared.play(.good, on: soundOn) } else { warnTick += 1 }
        persist()
        activeSheet = .result
    }

    /// 結果を閉じたら：もう一度引けるように戻す。価値を感じた直後（★2 以上）に、1 日 1 回だけ Pro を見せる
    func resultClosed() {
        guard let r = result else { return }
        if !pro && r.stars >= 2 && lastPaywallDay != today && save.days.count >= 1 {
            lastPaywallDay = today
            activeSheet = .paywall
        }
    }

    func retry() {
        phase = .plan
        minute = 0
        walk = 0
        pops = []
        banner = nil
        activeSheet = nil
        press()
    }

    func openPaywall() {
        activeSheet = .paywall
        press()
    }

    // MARK: 手応え

    func press() {
        pressTick += 1
        SoundBox.shared.play(.tap, on: soundOn)
    }

    func pop(_ c: Cell, _ text: String, _ good: Bool) {
        let p = Pop(cell: c, text: text, good: good)
        pops.append(p)
        if pops.count > 6 { pops.removeFirst() }
        guard !still else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            self?.pops.removeAll { $0.id == p.id }
        }
    }

    // MARK: 撮影・デモ用

    /// 解き手の道順を置く（撮影とデモ）
    func stage(_ p: Plan, minute m: Double? = nil, phase ph: Phase = .plan) {
        var p2 = p
        if pro && p2.routes.count < 2 {
            p2.routes.append([night.town.depot])
            p2.departures.append(120)
        }
        plan = p2
        refreshPreview()
        phase = ph
        if let m { minute = m }
    }
}
