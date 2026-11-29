import SwiftUI

@main
struct PlowDawnApp: App {
    /// アプリ全体で 1 つだけ（App の init は何度も呼ばれることがあるので、ここで作り直さない）
    private let model = Launch.shared

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}

struct RootView: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        ZStack {
            if !model.onboarded {
                OnboardingView().transition(.opacity)
            } else if model.screen == .play {
                PlayView().transition(.opacity)
            } else {
                HomeView().transition(.opacity)
            }
        }
        .animation(Launch.isFreshUITest ? nil : .easeOut(duration: 0.25), value: model.screen)
        // UI テストでは画面の切り替えの動きを止める（消えていく部品を XCUITest が拾って「押せない」と落ちないように）
        .transaction { t in
            if Launch.isFreshUITest {
                t.disablesAnimations = true
                t.animation = nil
            }
        }
        .environment(model)
        // 雪の夜の色を自前で描くので、ライトに固定する（地図の白い雪と夜の紺は、ダークモードでも同じに見せたい）
        .preferredColorScheme(.light)
        .sheet(item: $model.activeSheet, onDismiss: {
            if model.result != nil && model.screen == .play && model.phase == .done { model.resultClosed() }
        }) { sheet in
            SheetContent(sheet: sheet)
                .environment(model)
                .environment(\.locale, Lang.locale)
                .presentationCornerRadius(Theme.radiusL)
                .presentationDetents([.large])
        }
        // 手応えの表（README）：押す・道を引く・救急車/燃料切れ・うまくいった・全部つながった・夜明け
        .sensoryFeedback(trigger: model.pressTick) { _, _ in model.hapticsOn ? .selection : nil }
        .sensoryFeedback(trigger: model.stepTick) { _, _ in model.hapticsOn ? .impact(weight: .light, intensity: 0.45) : nil }
        .sensoryFeedback(trigger: model.warnTick) { _, _ in model.hapticsOn ? .error : nil }
        .sensoryFeedback(trigger: model.goodTick) { _, _ in model.hapticsOn ? .impact(weight: .medium) : nil }
        .sensoryFeedback(trigger: model.perfectTick) { _, _ in model.hapticsOn ? .success : nil }
        .sensoryFeedback(trigger: model.dawnTick) { _, _ in model.hapticsOn ? .impact(weight: .heavy, intensity: 0.6) : nil }
        .modifier(WideOverride(on: Launch.scene == "wide" || Launch.scene == "widehome"))
        .task { await Launch.run(model) }
        .task { await model.purchases.load(); model.syncPro() }
        .onAppear {
            model.reduceMotion = reduceMotion
            model.warmUp()
        }
        .onChange(of: reduceMotion) { _, v in model.reduceMotion = v }
        .onChange(of: scenePhase) { _, phase in
            guard !model.still, !Launch.isDemo, phase == .active else { return }
            model.now = Date()
            model.save.refreshStreak(today: model.today, yesterday: model.yesterday)
        }
        .environment(\.locale, Lang.locale)
    }
}

/// 撮影の場面 wide だけ、広い画面の並べ方（size class regular）を強制する（Duo の内側は CI で描かれないため）
struct WideOverride: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.environment(\.horizontalSizeClass, .regular) } else { content }
    }
}

/// 起動の仕方：ふつう・撮影（-screenshotScene <名前>）・デモ（-demo）・UI テスト（-uiTestFresh）。
/// 撮影とデモは見本のデータで動かし、保存されたデータを書き換えない
@MainActor
enum Launch {
    /// 撮る画面の名前。後ろに _ja を付けると日本語で撮る（CI のシミュレータは英語のため）
    static var scene: String? {
        var value = UserDefaults.standard.string(forKey: "screenshotScene") ?? ""
        if value.hasSuffix("_ja") { value = String(value.dropLast(3)) }
        return value.isEmpty || value == "launch" ? nil : value
    }

    static var forcesJapanese: Bool {
        UserDefaults.standard.string(forKey: "screenshotScene")?.hasSuffix("_ja") ?? false
    }

    static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    static var isFreshUITest: Bool { ProcessInfo.processInfo.arguments.contains("-uiTestFresh") }

    static let shared: AppModel = makeModel()

    /// 撮影の日（決まった日にして、今夜の町が毎回同じになるように）
    static func stageDate() -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 22, minute: 30)) ?? Date()
    }

    static func makeModel() -> AppModel {
        Lang.forcedJapanese = forcesJapanese
        if isFreshUITest {
            let model = AppModel(persists: false, now: stageDate())
            model.soundOn = false
            model.calm = true
            return model
        }
        guard isDemo || scene != nil else { return AppModel() }
        let model = AppModel(persists: false, now: stageDate())
        model.still = scene != nil
        let name = scene ?? ""
        model.onboarded = !name.hasPrefix("onboarding")
        model.onboardingPage = name == "onboarding2" ? 1 : (name == "onboarding3" ? 2 : 0)
        if name != "empty" && !name.hasPrefix("onboarding") {
            model.save = sampleSave(model)
        }
        if isDemo { model.save.tutorialDone = true }
        return model
    }

    /// 見本：遊んで 5 夜目くらい
    static func sampleSave(_ model: AppModel) -> SaveData {
        var s = SaveData()
        s.townStars = [0: 3, 1: 2, 2: 3, 3: 1, 5: 2, 7: 3, 8: 2, 11: 1]
        s.streak = 4
        s.bestStreak = 6
        s.lastDaily = model.yesterday
        s.tutorialDone = true
        s.peopleTotal = 214
        s.ambulanceTotal = 3
        for (i, st) in [3, 2, 0, 2, 3].enumerated() where st > 0 {
            let day = Days.offset(model.now, days: -(5 - i), calendar: model.calendar)
            let n = model.dailyNight(day)
            let total = n.town.totalPeople
            let arrived = st == 3 ? total : Int(Double(total) * 0.8)
            s.days[day] = DayRecord(arrived: arrived, total: total, stars: st, ambulance: st == 3, town: n.town.index)
        }
        return s
    }

    static func run(_ model: AppModel) async {
        if isDemo {
            await Demo.play(model)
            return
        }
        guard let scene else { return }
        if scene.hasPrefix("onboarding") { return }
        let night = model.todayNight
        let best = Solver.best(night).plan
        func partial(_ p: Plan, _ share: Double) -> Plan {
            var q = p
            q.routes[0] = Array(p.routes[0].prefix(max(2, Int(Double(p.routes[0].count) * share))))
            return q
        }
        switch scene {
        case "play", "wide":
            model.start(night, run: .daily(model.today))
            model.stage(partial(best, 0.7))
        case "early":
            // 0:00 に出て近い順：早すぎて朝には埋まる道が灰色の点線になる
            model.start(night, run: .daily(model.today))
            model.stage(Solver.naive(night))
        case "running":
            model.start(night, run: .daily(model.today))
            model.stage(best, minute: Double(best.departures[0] + 150), phase: .running)
            model.banner = tr("救急車が通れた！", "The ambulance got through!")
        case "morning":
            model.start(night, run: .daily(model.today))
            model.stage(best, minute: Double(Rules.dawn), phase: .morning)
            model.walkPaths = night.town.houses.map { model.preview.walkPath($0) }
            model.walk = 0.55
        case "result":
            model.start(night, run: .daily(model.today))
            model.stage(best, minute: Double(Rules.dawn), phase: .done)
            model.walkPaths = night.town.houses.map { model.preview.walkPath($0) }
            model.walk = 1
            let o = model.preview
            model.result = NightResult(arrived: o.arrivedPeople, total: night.town.totalPeople, ambulance: o.ambulanceMadeIt, fuelOut: false,
                                       town: night.town.index, kind: .daily(model.today), counts: true, streak: 5, newBest: true, houses: o.arrivedHouses)
            model.activeSheet = .result
        case "pro":
            model.forcePro = true
            let n = model.townNight(23)
            model.start(n, run: .town(23))
            let b = Solver.best(n).plan
            var p = partial(b, 0.5)
            p.routes.append([n.town.depot])
            p.departures.append(200)
            model.stage(p)
            model.plow = 1
        case "towns": model.activeSheet = .towns
        case "days": model.activeSheet = .days
        case "settings": model.activeSheet = .settings
        case "paywall": model.activeSheet = .paywall
        default: break
        }
    }
}

/// デモの再生（YouTube の録画用。人の操作なしで約 18 秒）
/// 今夜の町 → 道順を指でなぞる → 出発の時刻を決める → 出動して夜を早回し（救急車）→ 朝、人が歩き出す → 結果
@MainActor
enum Demo {
    static func play(_ model: AppModel) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        model.soundOn = true
        model.onboarded = true
        await wait(1.8)
        model.startDaily()
        await wait(0.8)
        let best = Solver.best(model.night).plan
        model.beginStroke()
        for cell in best.routes[0].dropFirst().prefix(70) {
            model.touch(cell)
            await wait(0.035)
        }
        // 残りはまとめて置く（録画の長さを 20 秒に収める）
        model.stage(Plan(routes: [best.routes[0]], departures: [model.plan.departures[0]]))
        model.endStroke()
        await wait(0.4)
        let steps = (best.departures[0] - model.departure) / (Rules.departureStep * 3)
        for _ in 0..<abs(steps) {
            model.shiftDeparture(steps > 0 ? Rules.departureStep * 3 : -Rules.departureStep * 3)
            await wait(0.25)
        }
        model.stage(best)
        await wait(0.6)
        model.deploy()
    }
}
