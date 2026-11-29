import SwiftUI

/// ホーム：今夜の町・連続日数・町の星・のべ人数
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { geo in
            let wide = sizeClass == .regular && geo.size.width >= 600
            ZStack {
                LinearGradient(colors: [Theme.nightDeep, Theme.night, Color(hex: 0x2C3E63)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                StarField(minute: 0).ignoresSafeArea().allowsHitTesting(false)
                Snowfall(paused: model.still || model.calm || model.activeSheet != nil, heavy: false).ignoresSafeArea().allowsHitTesting(false)
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 12) {
                            titleBar
                            tonightCard
                        }
                        VStack(spacing: 12) {
                            statsPanel
                            menuGrid
                            Spacer(minLength: 0)
                            mainButton
                        }
                        .frame(width: min(360, geo.size.width * 0.42))
                    }
                    .padding(16)
                } else {
                    VStack(spacing: 10) {
                        titleBar
                        tonightCard
                        statsPanel
                        menuGrid
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .safeAreaInset(edge: .bottom, spacing: 8) {
                        mainButton
                            .padding(.horizontal, 16)
                            .padding(.bottom, 6)
                    }
                }
            }
        }
    }

    // MARK: 題字

    private var titleBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("ゆきかき夜明け", "Plow by Dawn"))
                    .font(Theme.title(30))
                    .foregroundStyle(Theme.snow)
                    .kerning(-0.5)
                Text(tr("大雪の夜、朝 7 時までに町をつなげ", "Clear the town before 7 a.m."))
                    .font(Theme.label(13, .medium))
                    .foregroundStyle(Theme.snowShade)
                    .kerning(0.6)
            }
            Spacer()
            VStack(spacing: 0) {
                Text("\(model.save.streak)")
                    .font(Theme.title(26))
                    .foregroundStyle(Theme.beaconGlow)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(tr("夜連続", "nights"))
                    .font(Theme.label(10, .semibold))
                    .foregroundStyle(Theme.snowShade)
            }
            .frame(width: 64, height: 58)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).stroke(Theme.nightLine, lineWidth: 1.5))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trf("%d 夜連続", "%d nights in a row", model.save.streak))
        }
    }

    // MARK: 今夜の町

    private var tonightCard: some View {
        let ready = model.todayReady
        let n = ready ?? NightMaker.sketch(town: NightMaker.dailyTown(model.today))
        let record = model.save.days[model.today]
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("今夜の町", "Tonight's town"))
                    .font(Theme.label(12, .bold))
                    .foregroundStyle(Theme.beaconDeep)
                    .kerning(0.8)
                Text(TownNames.name(n.town.index))
                    .font(Theme.title(22))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                if let r = record {
                    StarsRow(stars: r.stars, size: 16)
                }
            }
            TownCanvas(state: MapState(night: n, outcome: Simulator.run(n, Plan.empty(n)), plan: Plan.empty(n), plow: 0, minute: 0,
                                       phase: .plan, walk: 0, showForecast: false, beaconOn: true))
                .aspectRatio(CGFloat(Town.cols) / CGFloat(Town.rows), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .layoutPriority(-1)
                .allowsHitTesting(false)
            HStack(spacing: 6) {
                fact("snowflake", ready == nil ? "…" : trf("%.1f cm/時", "%.1f cm/h", n.rate))
                fact("person.2.fill", trf("%d 人", "%d people", n.town.totalPeople))
                fact("cross.case.fill", ready == nil ? "…" : Clock.text(n.ambulance.minute), tint: Theme.red)
                fact("fuelpump.fill", ready == nil ? "…" : "\(n.tank)")
            }
            if let r = record {
                Text(trf("今夜の結果：%d / %d 人が朝に着いた%@", "Tonight: %d of %d people made it%@", r.arrived, r.total, r.ambulance ? tr("・救急車も間に合った", " · ambulance made it") : ""))
                    .font(Theme.body(13, .medium))
                    .foregroundStyle(Theme.inkSoft)
            } else if model.save.streak == 0 && model.save.lastDaily != nil {
                Text(tr("おかえり。今夜も町が雪に埋もれそう。", "Welcome back. The town is snowing in again."))
                    .font(Theme.body(13, .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(14)
        .snowPanel()
        .frame(maxHeight: .infinity)
    }

    private func fact(_ icon: String, _ text: String, tint: Color = Theme.inkSoft) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
            Text(text).font(Theme.label(12, .semibold)).foregroundStyle(Theme.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .frame(height: 26)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(Theme.snowSoft))
    }

    // MARK: 積み上げ

    private var statsPanel: some View {
        HStack(spacing: 0) {
            stat("\(model.save.peopleTotal)", tr("朝に届けた人", "People delivered"))
            Divider().frame(height: 30).overlay(Theme.nightLine)
            stat("\(model.save.starsTotal)/\((model.pro ? TownMaker.allTowns : TownMaker.freeTowns) * 3)", tr("町の星", "Town stars"))
            Divider().frame(height: 30).overlay(Theme.nightLine)
            stat("\(model.save.ambulanceTotal)", tr("救急車", "Ambulances"))
        }
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.nightDeep.opacity(0.6)))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(Theme.title(20)).foregroundStyle(Theme.snow).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(Theme.label(11, .medium)).foregroundStyle(Theme.snowShade).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: メニュー

    private var menuGrid: some View {
        HStack(spacing: 8) {
            menuButton("map.fill", tr("町をえらぶ", "Towns"), id: "main.towns") { model.activeSheet = .towns; model.press() }
            menuButton("calendar", tr("過去の夜", "Past nights"), id: "main.days") { model.activeSheet = .days; model.press() }
            menuButton("gearshape.fill", tr("設定", "Settings"), id: "main.settings") { model.activeSheet = .settings; model.press() }
        }
    }

    private func menuButton(_ icon: String, _ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.beaconDeep)
                Text(title).font(Theme.label(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier(id)
    }

    private var mainButton: some View {
        Button { model.startDaily() } label: {
            HStack(spacing: 8) {
                Image(systemName: "light.beacon.max.fill")
                Text(model.playedToday ? tr("今夜の町をもう一度", "Replay tonight's town") : tr("今夜の町へ出動", "Head out tonight"))
            }
            .font(Theme.title(19))
            .frame(maxWidth: .infinity)
            .frame(height: 56)
        }
        .buttonStyle(BeaconStyle())
        .accessibilityIdentifier("main.daily")
    }
}

/// 星の並び
struct StarsRow: View {
    let stars: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < stars ? Theme.beacon : Theme.snowDeep)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("星 %d", "%d stars", stars))
    }
}
