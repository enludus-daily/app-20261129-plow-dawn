import StoreKit
import SwiftUI

struct SheetContent: View {
    let sheet: Sheet

    var body: some View {
        switch sheet {
        case .result: ResultSheet()
        case .towns: TownsSheet()
        case .days: DaysSheet()
        case .settings: SettingsSheet()
        case .paywall: PaywallSheet()
        case .howto: HowtoSheet()
        }
    }
}

/// シートの見出し：雪の積もった夜空の帯
struct SheetHeader: View {
    @Environment(AppModel.self) private var model
    let title: String
    var subtitle: String?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Theme.nightDeep, Theme.night], startPoint: .top, endPoint: .bottom)
            StarField(minute: 0).allowsHitTesting(false)
            SnowCap().fill(Theme.snow).frame(height: 16).frame(maxHeight: .infinity, alignment: .bottom).offset(y: 2)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.title(26)).foregroundStyle(Theme.snow)
                    if let subtitle {
                        Text(subtitle).font(Theme.label(13, .medium)).foregroundStyle(Theme.snowShade)
                    }
                }
                Spacer()
                Button { model.activeSheet = nil; model.press() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44)
                }
                .buttonStyle(PressStyle(fill: Theme.nightLine, ink: Theme.snow, edge: Theme.nightDeep))
                .accessibilityLabel(tr("閉じる", "Close"))
                .accessibilityIdentifier("main.close")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
        }
        .frame(height: 112)
    }
}

// MARK: - 結果

struct ResultSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let r = model.result ?? NightResult(arrived: 0, total: 1, ambulance: false, fuelOut: false, town: 0, kind: .town(0), counts: false)
        VStack(spacing: 0) {
            SheetHeader(title: headline(r), subtitle: TownNames.name(r.town))
            ScrollView {
                VStack(spacing: 14) {
                    StarsRow(stars: r.stars, size: 34)
                        .padding(.top, 6)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(r.percent)")
                            .font(Theme.title(64))
                            .kerning(-2)
                            .foregroundStyle(Theme.ink)
                            .monospacedDigit()
                        Text("%")
                            .font(Theme.title(28))
                            .foregroundStyle(Theme.inkSoft)
                    }
                    Text(trf("%d / %d 人が朝 7 時に着いた", "%d of %d people arrived by 7:00", r.arrived, r.total))
                        .font(Theme.body(15, .medium))
                        .foregroundStyle(Theme.inkSoft)
                    HouseStrip(houses: r.houses)
                    if model.night.town.index == r.town {
                        TownCanvas(state: MapState(night: model.night, outcome: model.preview, plan: model.plan, plow: model.plow, minute: Double(Rules.dawn),
                                                   phase: .done, walk: 1, showForecast: false, beaconOn: true, paths: model.walkPaths))
                            .aspectRatio(CGFloat(Town.cols) / CGFloat(Town.rows), contentMode: .fit)
                            .frame(maxHeight: 300)
                            .allowsHitTesting(false)
                    }
                    VStack(spacing: 8) {
                        line(icon: "cross.case.fill", ok: r.ambulance, r.ambulance ? tr("救急車が病院まで通れた", "The ambulance reached the hospital") : tr("救急車が雪で通れなかった", "The ambulance got stuck"))
                        line(icon: "fuelpump.fill", ok: !r.fuelOut, r.fuelOut ? tr("途中で燃料が切れた（給油所に寄ろう）", "Ran out of fuel (stop at the gas station)") : tr("燃料はもった", "Fuel lasted"))
                        if r.counts && r.kind.isDaily {
                            line(icon: "flame.fill", ok: true, trf("%d 夜つづけて出動", "Streak: %d nights", r.streak))
                        }
                        if r.newBest {
                            line(icon: "star.fill", ok: true, tr("この町の星を更新した", "New best for this town"))
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.snowSoft))
                    Text(advice(r))
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            HStack(spacing: 8) {
                ShareLink(item: ShareText.make(r, day: r.kind.day, townName: TownNames.name(r.town))) {
                    Label(tr("共有", "Share"), systemImage: "square.and.arrow.up")
                        .font(Theme.label(15, .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("main.share")
                Button { model.retry() } label: {
                    Label(tr("引き直す", "Try again"), systemImage: "arrow.counterclockwise")
                        .font(Theme.label(15, .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("main.retry")
                Button { model.activeSheet = nil; model.quit() } label: {
                    Text(tr("ホームへ", "Home"))
                        .font(Theme.title(17))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                .buttonStyle(BeaconStyle())
                .accessibilityIdentifier("main.home")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
        .background(Theme.snow)
    }

    private func headline(_ r: NightResult) -> String {
        switch r.stars {
        case 3: tr("町じゅう、つながった", "The whole town is open")
        case 2: tr("ほとんど届いた", "Almost everyone made it")
        case 1: tr("半分の人が着いた", "Half the town made it")
        default: tr("町が雪に埋もれた", "The town is snowed in")
        }
    }

    private func advice(_ r: NightResult) -> String {
        if r.fuelOut { return tr("燃料が足りないときは、給油所（オレンジの枠）を道順に入れると満タンになる。", "When fuel is short, route through the gas station (orange box) to refill.") }
        if r.share < 0.75 { return tr("早くかいた道は、朝までにまた積もる。出発を遅らせて、町の外れから駅へ向かってかこう。", "Roads cleared early fill back in. Leave later and work from the edge of town toward the station.") }
        if !r.ambulance { return tr("救急車の時刻までに、赤い十字の家から病院までを先にかいておこう。", "Before the call, clear the way from the red-cross house to the hospital.") }
        return tr("吹きだまり（波の線）は最後にかくと、朝まで持ちやすい。", "Clear drifts (wavy lines) last so they stay open till dawn.")
    }

    private func line(icon: String, ok: Bool, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(ok ? Theme.beaconDeep : Theme.red).frame(width: 22)
            Text(text).font(Theme.body(14, .medium)).foregroundStyle(Theme.ink)
            Spacer()
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? Theme.ok : Theme.red)
        }
    }
}

/// 家ごとの着いた・着かない（共有の絵と同じ並び）
struct HouseStrip: View {
    let houses: [Bool]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(houses.enumerated()), id: \.offset) { _, ok in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(ok ? Theme.beacon : Theme.snowShade)
                    .frame(width: 14, height: 14)
                    .overlay(
                        Triangle().fill(ok ? Theme.beaconDeep : Theme.snowDeep).frame(width: 14, height: 6).offset(y: -9)
                    )
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("%d 軒中 %d 軒から着いた", "%2$d of %1$d houses made it", houses.count, houses.filter { $0 }.count))
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 町をえらぶ

struct TownsSheet: View {
    @Environment(AppModel.self) private var model
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: tr("町をえらぶ", "Towns"), subtitle: trf("星 %d / %d", "Stars %d / %d", model.save.starsTotal, TownMaker.allTowns * 3))
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(0..<TownMaker.allTowns, id: \.self) { i in
                        TownTile(index: i, stars: model.save.townStars[i] ?? 0, locked: !model.unlocked(i))
                            .onTapGesture { model.startTown(i) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier(i == 0 ? "main.town0" : "town\(i)")
                    }
                }
                .padding(16)
            }
        }
        .background(Theme.snow)
    }
}

struct TownTile: View {
    let index: Int
    let stars: Int
    let locked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(format: "%02d", index + 1)).font(Theme.clock(12)).foregroundStyle(Theme.inkSoft)
                Spacer()
                if locked { Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.beaconDeep) }
            }
            TownThumb(index: index)
                .frame(height: 86)
                .frame(maxWidth: .infinity)
            Text(TownNames.name(index)).font(Theme.label(14, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
            StarsRow(stars: stars, size: 11)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(locked ? Theme.snowSoft : Color.white).shadow(color: Theme.snowDeep, radius: 0, y: 3))
        .opacity(locked ? 0.75 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TownNames.name(index) + (locked ? tr("（Pro）", " (Pro)") : "") + trf("、星 %d", ", %d stars", stars))
    }
}

/// 町の小さな地図（雪の 0:00）
struct TownThumb: View {
    let index: Int
    var body: some View {
        let town = TownMaker.make(index: index)
        let night = Night(town: town, rate: 2, tank: 100, ambulance: Ambulance(house: 0, minute: 999), seed: 0)
        TownCanvas(state: MapState(night: night, outcome: Simulator.run(night, Plan.empty(night)), plan: Plan.empty(night), plow: 0,
                                   minute: 300, phase: .plan, walk: 0, showForecast: false, beaconOn: false))
            .aspectRatio(CGFloat(Town.cols) / CGFloat(Town.rows), contentMode: .fit)
            .accessibilityHidden(true)
    }
}

/// 町の性格の小さな絵（坂・港・学校・川・家並み）
struct StyleGlyph: View {
    let style: TownStyle
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            switch style {
            case .hills:
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h))
                p.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.2), control: CGPoint(x: w * 0.25, y: h * 0.2))
                p.addQuadCurve(to: CGPoint(x: w, y: h), control: CGPoint(x: w * 0.75, y: h * 0.2))
                ctx.fill(p, with: .color(Theme.snowShade))
            case .port:
                ctx.fill(Path(CGRect(x: 0, y: h * 0.6, width: w, height: h * 0.4)), with: .color(Color(hex: 0x3B5D86)))
                ctx.fill(Path(CGRect(x: w * 0.2, y: h * 0.3, width: w * 0.12, height: h * 0.3)), with: .color(Theme.inkSoft))
            case .river:
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h * 0.5))
                p.addCurve(to: CGPoint(x: w, y: h * 0.5), control1: CGPoint(x: w * 0.3, y: h * 0.1), control2: CGPoint(x: w * 0.6, y: h * 0.9))
                ctx.stroke(p, with: .color(Color(hex: 0x3B5D86)), lineWidth: 7)
            case .campus:
                ctx.fill(Path(roundedRect: CGRect(x: w * 0.25, y: h * 0.25, width: w * 0.5, height: h * 0.7), cornerRadius: 3), with: .color(Color(hex: 0xD9C9A8)))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.44, y: h * 0.35, width: w * 0.12, height: w * 0.12)), with: .color(Color(hex: 0x3E7CB1)))
            case .plain:
                for i in 0..<4 {
                    let x = w * (0.08 + CGFloat(i) * 0.23)
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h * 0.4, width: w * 0.18, height: h * 0.55), cornerRadius: 2), with: .color(Theme.roofs[i % 4]))
                    ctx.fill(Path(roundedRect: CGRect(x: x + 2, y: h * 0.4 + 2, width: w * 0.18 - 4, height: h * 0.2), cornerRadius: 2), with: .color(.white))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 過去の夜

struct DaysSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: tr("過去の夜", "Past nights"), subtitle: trf("いちばん長い連続 %d 夜", "Best streak %d nights", model.save.bestStreak))
            ScrollView {
                VStack(spacing: 8) {
                    if model.save.days.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "moon.stars.fill").font(.system(size: 30)).foregroundStyle(Theme.snowDeep)
                            Text(tr("まだ記録がありません。今夜の町に出動すると、ここに夜ごとの結果がたまります。", "No nights yet. Head out tonight and your results will collect here."))
                                .font(Theme.body(14))
                                .foregroundStyle(Theme.inkSoft)
                                .multilineTextAlignment(.center)
                        }
                        .padding(24)
                    }
                    ForEach(1...30, id: \.self) { back in
                        let day = Days.offset(model.now, days: -back + 1, calendar: model.calendar)
                        dayRow(day, record: model.save.days[day], isToday: back == 1)
                    }
                }
                .padding(16)
            }
        }
        .background(Theme.snow)
    }

    private func dayRow(_ day: String, record: DayRecord?, isToday: Bool) -> some View {
        Button {
            if isToday { model.startDaily() } else { model.startPast(day) }
        } label: {
            HStack(spacing: 10) {
                Text(String(day.suffix(5)))
                    .font(Theme.clock(14))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 56, alignment: .leading)
                Text(TownNames.name(model.dailyNight(day).town.index))
                    .font(Theme.label(14, .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer()
                if let r = record {
                    Text("\(Int((Double(r.arrived) / Double(max(1, r.total)) * 100).rounded()))%")
                        .font(Theme.clock(13))
                        .foregroundStyle(Theme.inkSoft)
                    StarsRow(stars: r.stars, size: 11)
                } else if !isToday && !model.pro {
                    Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.beaconDeep)
                } else {
                    Text(isToday ? tr("今夜", "Tonight") : tr("未出動", "Not played")).font(Theme.label(12, .medium)).foregroundStyle(Theme.inkSoft)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous).fill(isToday ? Theme.beaconPaper : Color.white))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 設定

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            SheetHeader(title: tr("設定", "Settings"))
            ScrollView {
                VStack(spacing: 12) {
                    group(tr("音と振動", "Sound & haptics")) {
                        Toggle(tr("効果音", "Sound effects"), isOn: $model.soundOn)
                        Toggle(tr("振動", "Haptics"), isOn: $model.hapticsOn)
                    }
                    group(tr("遊びかた", "Play")) {
                        Toggle(isOn: Binding(get: { model.relaxed && model.pro }, set: { v in if model.pro { model.relaxed = v } else { model.openPaywall() } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("のんびりモード（Pro）", "Relaxed mode (Pro)"))
                                Text(tr("町をえらんで遊ぶとき、雪が弱く燃料が多い", "Lighter snow and more fuel in chosen towns")).font(Theme.body(12)).foregroundStyle(Theme.inkSoft)
                            }
                        }
                        Button { model.activeSheet = .howto } label: {
                            row(tr("遊び方をもう一度見る", "See how to play"), icon: "questionmark.circle")
                        }
                        .accessibilityIdentifier("main.howto")
                    }
                    group(tr("Pro", "Pro")) {
                        if model.pro {
                            row(tr("Pro を使えます。ありがとうございます", "Pro is active. Thank you!"), icon: "checkmark.seal.fill")
                        } else {
                            Button { model.openPaywall() } label: { row(tr("Pro でできること", "What Pro adds"), icon: "light.beacon.max") }
                        }
                        Button {
                            Task { await model.purchases.restore(); model.syncPro() }
                        } label: { row(tr("購入を復元", "Restore purchases"), icon: "arrow.clockwise") }
                    }
                    group(tr("プライバシー", "Privacy")) {
                        Text(tr("記録は端末の中だけに保存し、外に送りません。ログイン・広告・解析はありません。", "Your records stay on this device. No login, no ads, no analytics."))
                            .font(Theme.body(13))
                            .foregroundStyle(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
                .tint(Theme.beaconDeep)
            }
        }
        .background(Theme.snow)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.label(12, .bold)).foregroundStyle(Theme.beaconDeep).kerning(0.8)
            content()
                .font(Theme.body(15, .medium))
                .foregroundStyle(Theme.ink)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Color.white).shadow(color: Theme.snowShade, radius: 0, y: 2))
    }

    private func row(_ title: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Theme.beaconDeep).frame(width: 22)
            Text(title).foregroundStyle(Theme.ink)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.snowDeep)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }
}

// MARK: - Pro

struct PaywallSheet: View {
    @Environment(AppModel.self) private var model
    @State private var buying = false
    @State private var message: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: tr("ゆきかき夜明け Pro", "Plow by Dawn Pro"), subtitle: tr("1 回の購入で、ずっと", "One purchase, forever"))
            ScrollView {
                VStack(spacing: 10) {
                    perk("map.fill", tr("町が 20 → 50", "50 towns instead of 20"), tr("港町・坂の町・川の町など 30 の町が増える。給油所が 2 つの町も", "30 more harbor, hill and river towns, some with two gas stations"))
                    perk("car.2.fill", tr("除雪車 2 台", "Two plows"), tr("1 号車と 2 号車で、別々の道順と出発の時刻を引ける", "Draw separate routes and start times for plow 1 and plow 2"))
                    perk("calendar", tr("過去 30 夜", "Past 30 nights"), tr("逃した夜の町も、あとから出動できる", "Play any daily town you missed"))
                    perk("leaf.fill", tr("のんびりモード", "Relaxed mode"), tr("雪が弱く燃料が多い夜で、町の星を集める", "Lighter snow and more fuel for collecting stars"))
                    Text(tr("今夜の町・町 20・救急車・星・共有は、ずっと無料です。", "Tonight's town, 20 towns, ambulances, stars and sharing stay free."))
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                    if let message {
                        Text(message).font(Theme.body(13, .medium)).foregroundStyle(Theme.red)
                    }
                }
                .padding(16)
            }
            VStack(spacing: 6) {
                if let product = model.purchases.products.first {
                    Button {
                        Task {
                            buying = true
                            let outcome = await model.purchases.purchase(product)
                            buying = false
                            model.syncPro()
                            switch outcome {
                            case .purchased: model.activeSheet = nil
                            case .failed: message = tr("購入できませんでした。時間をおいて試してください。", "The purchase didn't go through. Please try again later.")
                            case .pending: message = tr("承認を待っています。", "Waiting for approval.")
                            case .cancelled: break
                            }
                        }
                    } label: {
                        Text(trf("Pro にする（%@・買い切り）", "Get Pro (%@, one-time)", product.displayPrice))
                            .font(Theme.title(18))
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                    }
                    .buttonStyle(BeaconStyle(enabled: !buying))
                    .disabled(buying)
                    .accessibilityIdentifier("main.buy")
                } else {
                    Text(model.purchases.loadState == .loading ? tr("読み込み中…", "Loading…") : tr("いまは購入できません。通信を確かめて、あとで開き直してください。", "Purchases aren't available right now. Check your connection and try again later."))
                        .font(Theme.body(13, .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 54)
                }
                Button {
                    Task { await model.purchases.restore(); model.syncPro() }
                } label: {
                    Text(tr("購入を復元", "Restore purchases")).font(Theme.label(14, .semibold)).foregroundStyle(Theme.inkSoft).frame(height: 36)
                }
                .accessibilityIdentifier("main.restore")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .background(Theme.snow)
    }

    private func perk(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.beaconDeep)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.beaconSoft))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.label(17, .bold)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.body(13)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Color.white).shadow(color: Theme.snowShade, radius: 0, y: 2))
    }
}

// MARK: - 遊び方

struct HowtoSheet: View {
    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: tr("遊び方", "How to play"))
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { i in
                        OnboardingPage(index: i, still: true)
                            .frame(height: 300)
                    }
                }
                .padding(16)
            }
        }
        .background(Theme.snow)
    }
}
