import SwiftUI

/// 夜の画面：雪の町の地図・時計と燃料・道順を引く・出動
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { geo in
            let wide = sizeClass == .regular
            ZStack {
                Theme.sky(model.minute).ignoresSafeArea()
                StarField(minute: model.minute).ignoresSafeArea().allowsHitTesting(false)
                if wide {
                    HStack(spacing: 14) {
                        VStack(spacing: 8) {
                            header
                            mapArea
                        }
                        VStack(spacing: 12) {
                            statusPanel
                            Spacer(minLength: 0)
                            controls
                        }
                        .frame(width: min(340, max(220, geo.size.width * 0.42)))
                    }
                    .padding(16)
                } else {
                    VStack(spacing: 8) {
                        header
                        mapArea
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .safeAreaInset(edge: .bottom, spacing: 8) {
                        VStack(spacing: 8) {
                            statusStrip
                            controls
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                    }
                }
            }
        }
    }

    // MARK: 上の帯

    private var header: some View {
        HStack(spacing: 10) {
            Button { model.quit() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(PressStyle(fill: Theme.night, ink: Theme.snow, edge: Theme.nightDeep))
            .accessibilityLabel(tr("ホームへ戻る", "Back to home"))
            .accessibilityIdentifier("main.quit")

            VStack(alignment: .leading, spacing: 1) {
                Text(titleText)
                    .font(Theme.title(20))
                    .foregroundStyle(model.minute >= 380 ? Theme.ink : Theme.snow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(subtitleText)
                    .font(Theme.label(12, .medium))
                    .foregroundStyle(model.minute >= 380 ? Theme.inkSoft : Theme.snowShade)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            ClockDial(minute: model.minute, phase: model.phase)
        }
    }

    private var titleText: String {
        switch model.run {
        case .daily: tr("今夜", "Tonight") + "・" + TownNames.name(model.night.town.index)
        case .past(let d): d + "・" + TownNames.name(model.night.town.index)
        case .town(let i): TownNames.name(i)
        }
    }

    private var subtitleText: String {
        trf("雪 %.1f cm/時・%d 人が朝 7 時に出かける", "Snow %.1f cm/h · %d people leave at 7:00", model.night.rate, model.night.town.totalPeople)
    }

    // MARK: 地図

    private var mapArea: some View {
        GeometryReader { geo in
            let g = MapGeometry(size: geo.size)
            ZStack {
                if model.still || model.calm || model.phase != .running {
                    townCanvas(blink: true)
                } else {
                    TimelineView(.periodic(from: .now, by: 0.6)) { tl in
                        townCanvas(blink: Int(tl.date.timeIntervalSinceReferenceDate / 0.6) % 2 == 0)
                    }
                }
                Snowfall(paused: model.still || model.calm || model.activeSheet != nil || model.phase == .done, heavy: model.phase != .morning)
                    .allowsHitTesting(false)
                ForEach(model.pops) { p in
                    Text(p.text)
                        .font(Theme.label(13, .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(p.good ? Theme.snow : Theme.red))
                        .foregroundStyle(p.good ? Theme.ink : .white)
                        .position(x: g.center(p.cell).x, y: g.center(p.cell).y - g.s * 0.6)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
                if let b = model.banner {
                    VStack {
                        Text(b)
                            .font(Theme.label(15, .bold))
                            .foregroundStyle(Theme.snow)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.night.opacity(0.92)))
                            .padding(.top, 10)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if model.phase == .plan && !model.save.tutorialDone && !model.hasRoute {
                    VStack {
                        Spacer()
                        CoachCard()
                            .padding(10)
                    }
                    .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard model.phase == .plan else { return }
                        if !model.stroking { model.beginStroke() }
                        if let c = g.cell(at: v.location) { model.touch(c) }
                    }
                    .onEnded { _ in model.endStroke() }
            )
            .accessibilityIdentifier("map")
        }
        .aspectRatio(CGFloat(Town.cols) / CGFloat(Town.rows), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(model.still ? nil : .spring(response: 0.35, dampingFraction: 0.75), value: model.pops)
        .animation(model.still ? nil : .easeOut(duration: 0.25), value: model.banner)
    }

    private func townCanvas(blink: Bool) -> some View {
        TownCanvas(state: MapState(night: model.night, outcome: model.preview, plan: model.plan, plow: model.plow,
                                   minute: model.phase == .plan ? 0 : model.minute, phase: model.phase, walk: model.walk,
                                   showForecast: true, beaconOn: blink, paths: model.walkPaths))
    }

    // MARK: 状態（燃料・終わる時刻・持つ道・救急車）

    private var trip: Trip { model.preview.trips.indices.contains(model.plow) ? model.preview.trips[model.plow] : Trip() }

    private var holdCount: (holds: Int, total: Int) {
        let r = model.route
        guard r.count > 1 else { return (0, 0) }
        var cells = Set<Cell>()
        var holds = Set<Cell>()
        for (k, c) in r.enumerated().dropFirst() where !model.night.town.at(c).alwaysClear {
            cells.insert(c)
            if k - 1 < trip.steps.count && model.preview.walkable(c, at: Rules.dawn) { holds.insert(c) }
        }
        return (holds.count, cells.count)
    }

    private var fuelLeft: Int { trip.steps.last?.fuel ?? model.night.tank }

    private var statusStrip: some View {
        HStack(spacing: 8) {
            FuelGauge(fuel: model.phase == .plan ? fuelLeft : currentFuel, tank: model.night.tank, out: trip.fuelOut)
            infoChip(icon: "clock", text: model.phase == .plan ? trf("終わり %@", "Done %@", Clock.text(trip.end)) : trf("出発 %@", "Out %@", Clock.text(model.departure)),
                     alert: trip.stoppedAtDawn)
            infoChip(icon: "checkmark.seal", text: trf("朝まで %d/%d", "Holds %d/%d", holdCount.holds, holdCount.total), alert: holdCount.holds < holdCount.total)
            AmbulanceChip(minute: model.night.ambulance.minute, called: model.minute >= Double(model.night.ambulance.minute) && model.phase != .plan)
        }
    }

    private var currentFuel: Int {
        let steps = trip.steps.filter { Double($0.minute) <= model.minute }
        return steps.last?.fuel ?? model.night.tank
    }

    private func infoChip(icon: String, text: String, alert: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold))
            Text(text).font(Theme.label(12, .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(alert ? Theme.red : Theme.ink)
        .padding(.horizontal, 8)
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous).fill(Theme.snow))
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("除雪の計器", "Plow gauges"))
                .font(Theme.label(13, .bold))
                .foregroundStyle(Theme.inkSoft)
                .kerning(0.6)
            FuelGauge(fuel: model.phase == .plan ? fuelLeft : currentFuel, tank: model.night.tank, out: trip.fuelOut)
            HStack {
                infoChip(icon: "clock", text: trf("終わり %@", "Done %@", Clock.text(trip.end)), alert: trip.stoppedAtDawn)
                infoChip(icon: "checkmark.seal", text: trf("朝まで %d/%d", "Holds %d/%d", holdCount.holds, holdCount.total), alert: holdCount.holds < holdCount.total)
            }
            AmbulanceChip(minute: model.night.ambulance.minute, called: model.minute >= Double(model.night.ambulance.minute) && model.phase != .plan)
            Legend()
        }
        .padding(14)
        .snowPanel()
    }

    // MARK: ボタン（下に固定）

    @ViewBuilder
    private var controls: some View {
        if model.phase == .plan {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if model.plan.routes.count > 1 {
                        ForEach(0..<model.plan.routes.count, id: \.self) { i in
                            Button { model.choosePlow(i) } label: {
                                Text(trf("%d 号車", "Plow %d", i + 1))
                                    .font(Theme.label(13, .bold))
                                    .frame(width: 64, height: 40)
                            }
                            .buttonStyle(PressStyle(fill: model.plow == i ? (i == 0 ? Theme.beaconSoft : Theme.ice) : Theme.snow))
                            .accessibilityIdentifier("main.plow\(i + 1)")
                        }
                    }
                    Button { model.hint() } label: {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.beaconDeep)
                            .frame(width: 48, height: 40)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(tr("ヒント", "Hint"))
                    .accessibilityIdentifier("main.hint")
                    DepartureStepper()
                }
                HStack(spacing: 8) {
                    Button { model.undo() } label: {
                        Label(tr("戻す", "Undo"), systemImage: "arrow.uturn.backward")
                            .font(Theme.label(15, .bold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("main.undo")
                    Button { model.clear() } label: {
                        Label(tr("消す", "Clear"), systemImage: "eraser")
                            .font(Theme.label(15, .bold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("main.clear")
                    Button { model.deploy() } label: {
                        Label(tr("出動", "Go"), systemImage: "light.beacon.max.fill")
                            .font(Theme.title(18))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                    }
                    .buttonStyle(BeaconStyle(enabled: model.hasRoute))
                    .disabled(!model.hasRoute)
                    .accessibilityIdentifier("main.deploy")
                }
            }
        } else {
            Button { model.skip() } label: {
                Label(model.phase == .running ? tr("朝まで早送り", "Skip to dawn") : tr("結果を見る", "See results"), systemImage: "forward.fill")
                    .font(Theme.label(16, .bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
            }
            .buttonStyle(PressStyle(fill: Theme.snow, ink: Theme.ink, edge: Theme.snowDeep))
            .accessibilityIdentifier("main.skip")
        }
    }
}

/// 出発の時刻（10 分刻み）
struct DepartureStepper: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            Button { model.shiftDeparture(-Rules.departureStep * 3) } label: {
                Image(systemName: "minus").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 40)
            }
            .accessibilityLabel(tr("出発を 30 分早く", "Leave 30 min earlier"))
            .accessibilityIdentifier("main.earlier")
            VStack(spacing: 0) {
                Text(tr("出発", "Leave at"))
                    .font(Theme.label(10, .semibold))
                    .foregroundStyle(Theme.inkSoft)
                Text(Clock.text(model.departure))
                    .font(Theme.clock(18))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            Button { model.shiftDeparture(Rules.departureStep * 3) } label: {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 40)
            }
            .accessibilityLabel(tr("出発を 30 分遅く", "Leave 30 min later"))
            .accessibilityIdentifier("main.later")
        }
        .foregroundStyle(Theme.ink)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.snow).shadow(color: Theme.snowDeep, radius: 0, y: 3))
        .frame(height: 44)
        .animation(.snappy, value: model.departure)
    }
}

/// 燃料計（目盛り 10・残りの量。切れたら赤）
struct FuelGauge: View {
    let fuel: Int
    let tank: Int
    let out: Bool

    var body: some View {
        let share = Double(max(0, fuel)) / Double(max(1, tank))
        HStack(spacing: 6) {
            Image(systemName: "fuelpump.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(out ? Theme.red : Theme.beaconDeep)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.snowShade)
                    Capsule().fill(out ? Theme.red : (share < 0.25 ? Theme.beacon : Theme.beaconDeep))
                        .frame(width: max(4, g.size.width * share))
                    HStack(spacing: 0) {
                        ForEach(1..<10, id: \.self) { _ in
                            Spacer()
                            Rectangle().fill(Theme.snow.opacity(0.7)).frame(width: 1)
                        }
                        Spacer()
                    }
                }
            }
            .frame(height: 10)
            Text(out ? tr("切れる", "Empty") : "\(max(0, fuel))")
                .font(Theme.clock(12))
                .foregroundStyle(out ? Theme.red : Theme.ink)
                .frame(minWidth: 30, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous).fill(Theme.snow))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(out ? tr("燃料が途中で切れる", "Fuel runs out on the way") : trf("燃料 残り %d / %d", "Fuel %d of %d left", fuel, tank))
    }
}

/// 救急車の呼び出しの札
struct AmbulanceChip: View {
    let minute: Int
    let called: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cross.case.fill").font(.system(size: 11, weight: .bold))
            Text(Clock.text(minute)).font(Theme.clock(12))
        }
        .foregroundStyle(called ? Color.white : Theme.red)
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous).fill(called ? Theme.red : Theme.snow))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("救急車の呼び出し %@。そのとき病院まで通れれば間に合う", "Ambulance call at %@. The road to the hospital must be clear then", Clock.text(minute)))
    }
}

/// 時計（夜 0:00 → 朝 7:00 の円弧と、デジタルの数字）
struct ClockDial: View {
    let minute: Double
    let phase: Phase

    var body: some View {
        let t = max(0, min(1, minute / Double(Rules.dawn)))
        ZStack {
            Circle().stroke(Theme.nightLine, lineWidth: 5)
            Circle().trim(from: 0, to: t)
                .stroke(minute >= Double(Rules.dawn) ? Theme.dawnGold : Theme.beacon, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text(phase == .plan ? "0:00" : Clock.text(Int(minute)))
                    .font(Theme.clock(15))
                    .foregroundStyle(minute >= 380 ? Theme.ink : Theme.snow)
                    .contentTransition(.numericText())
                Text(minute >= Double(Rules.dawn) ? tr("朝", "dawn") : tr("夜", "night"))
                    .font(Theme.label(9, .semibold))
                    .foregroundStyle(minute >= 380 ? Theme.inkSoft : Theme.snowShade)
            }
        }
        .frame(width: 58, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trf("時刻 %@", "Time %@", Clock.text(Int(minute))))
    }
}

/// 地図の見かた
struct Legend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row(Theme.beacon, dashed: false, tr("朝まで持つ道", "Stays clear till dawn"))
            row(Theme.buried, dashed: true, tr("朝には埋まる（早すぎ）", "Buried by dawn (too early)"))
            row(Theme.red, dashed: true, tr("走れない（燃料・時間）", "Unreachable (fuel/time)"))
            HStack(spacing: 6) {
                Image(systemName: "wind").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.snowDeep).frame(width: 26)
                Text(tr("波の線＝吹きだまり（早く埋まる）", "Waves = drifts (refill fast)")).font(Theme.body(12)).foregroundStyle(Theme.ink)
            }
        }
    }

    private func row(_ c: Color, dashed: Bool, _ text: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(c).frame(width: 26, height: 5).opacity(dashed ? 0.7 : 1)
            Text(text).font(Theme.body(12)).foregroundStyle(Theme.ink)
        }
    }
}

/// 初めての夜の案内
struct CoachCard: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.draw.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.beaconDeep)
            Text(tr("車庫（オレンジの縞）から、道を指でなぞって道順を引こう。出発の時刻も決めて「出動」。",
                    "Trace the streets from the depot (orange stripes) to draw a route. Pick a start time, then tap Go."))
                .font(Theme.body(13, .medium))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.snow.opacity(0.96)))
        .shadow(color: Theme.nightDeep.opacity(0.2), radius: 8, y: 4)
    }
}
