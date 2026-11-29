import SwiftUI

/// 案内 3 ページ（大雪の夜と朝 7 時 → 道順をなぞる動く見本 → 積もり直す雪と出発の時刻）
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.nightDeep, Theme.night], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            StarField(minute: 0).ignoresSafeArea()
            Snowfall(paused: model.still || model.calm, heavy: true).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 16) {
                Spacer(minLength: 8)
                OnboardingPage(index: model.onboardingPage, still: model.still || Launch.isFreshUITest)
                    .id(model.onboardingPage)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    .frame(maxWidth: 520)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule().fill(i == model.onboardingPage ? Theme.beacon : Theme.nightLine).frame(width: i == model.onboardingPage ? 22 : 8, height: 8)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .safeAreaInset(edge: .bottom, spacing: 12) {
                Group {
                    if model.onboardingPage < 2 {
                        Button {
                            withAnimation(Launch.isFreshUITest ? nil : .easeOut(duration: 0.3)) { model.onboardingPage += 1 }
                            model.press()
                        } label: {
                            Text(tr("つぎへ", "Next")).font(Theme.title(19)).frame(maxWidth: .infinity).frame(height: 56)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityIdentifier("main.onboardNext")
                    } else {
                        Button {
                            withAnimation(Launch.isFreshUITest ? nil : .easeOut(duration: 0.35)) { model.onboarded = true }
                            model.press()
                        } label: {
                            Text(tr("今夜の町へ", "To tonight's town")).font(Theme.title(19)).frame(maxWidth: .infinity).frame(height: 56)
                        }
                        .buttonStyle(BeaconStyle())
                        .accessibilityIdentifier("main.onboardStart")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
    }
}

struct OnboardingPage: View {
    let index: Int
    let still: Bool

    var body: some View {
        VStack(spacing: 16) {
            illustration
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .background(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).fill(Theme.snow))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
            VStack(spacing: 8) {
                Text(title)
                    .font(Theme.title(26))
                    .foregroundStyle(still && index >= 0 ? Theme.snow : Theme.snow)
                    .multilineTextAlignment(.center)
                Text(detail)
                    .font(Theme.body(15))
                    .foregroundStyle(Theme.snowShade)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 6)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.radiusL + 6, style: .continuous).fill(Theme.night.opacity(0.75)))
    }

    private var title: String {
        switch index {
        case 0: tr("大雪の夜。朝 7 時に町が動き出す", "A snowy night. The town wakes at 7")
        case 1: tr("道をなぞって、除雪車の道順を引く", "Trace streets to route your plow")
        default: tr("雪は降りつづく。いつ出るかが勝負", "It keeps snowing. Timing is everything")
        }
    }

    private var detail: String {
        switch index {
        case 0: tr("家の人は駅・学校・病院へ歩いて出かける。雪でつながっていない道は通れない。夜中には救急車の呼び出しも 1 回くる。",
                   "People walk to the station, school and hospital. Snowed-in streets block them. One ambulance call comes in the night.")
        case 1: tr("車庫からなぞると、除雪車が走る道になる。燃料が切れると止まるので、給油所に寄って満タンに。",
                   "Trace from the depot to set the plow's route. It stops when fuel runs out, so swing by the gas station.")
        default: tr("かいた道にもまた雪が積もる。早すぎると朝には埋まり、遅すぎると間に合わない。出発の時刻と、かく順番を決めよう。",
                    "Cleared roads fill back in. Too early and they're buried by dawn; too late and you won't finish. Choose when to leave and what to clear first.")
        }
    }

    @ViewBuilder
    private var illustration: some View {
        if still {
            OnboardingArt(index: index, t: 0.62)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                let t = (tl.date.timeIntervalSinceReferenceDate / 3.2).truncatingRemainder(dividingBy: 1)
                OnboardingArt(index: index, t: t)
            }
        }
    }
}

/// 案内の絵（Canvas）
struct OnboardingArt: View {
    let index: Int
    let t: Double

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            switch index {
            case 0:
                // 雪の夜の通り：家の灯りと、駅へ向かう人
                ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(Theme.night.opacity(0.85)))
                let road = CGRect(x: 0, y: h * 0.55, width: w, height: h * 0.18)
                ctx.fill(Path(road), with: .color(Theme.snowShade))
                for i in 0..<4 {
                    let x = w * (0.08 + CGFloat(i) * 0.22)
                    let house = CGRect(x: x, y: h * 0.22, width: w * 0.16, height: h * 0.28)
                    ctx.fill(Path(roundedRect: house, cornerRadius: 6), with: .color(Theme.roofs[i % 4]))
                    ctx.fill(Path(roundedRect: house.insetBy(dx: 4, dy: 4), cornerRadius: 4), with: .color(.white))
                    ctx.fill(Path(ellipseIn: CGRect(x: house.midX - 14, y: house.midY - 14, width: 28, height: 28)), with: .color(Theme.window.opacity(0.35)))
                    ctx.fill(Path(roundedRect: CGRect(x: house.midX - 5, y: house.midY - 4, width: 10, height: 8), cornerRadius: 1), with: .color(Theme.window))
                }
                // 駅
                let st = CGRect(x: w * 0.7, y: h * 0.78, width: w * 0.26, height: h * 0.16)
                ctx.fill(Path(roundedRect: st, cornerRadius: 6), with: .color(Color(hex: 0x5B6B84)))
                ctx.draw(Text(tr("駅", "Station")).font(Theme.label(13, .bold)).foregroundStyle(Color.white), at: CGPoint(x: st.midX, y: st.midY))
                // 時計 7:00
                ctx.draw(Text("7:00").font(Theme.clock(28)).foregroundStyle(Theme.dawnGold), at: CGPoint(x: w * 0.82, y: h * 0.12))
                for k in 0..<3 {
                    let x = w * (0.1 + (t + Double(k) * 0.12).truncatingRemainder(dividingBy: 1) * 0.6)
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: h * 0.6, width: 10, height: 10)), with: .color(Theme.beaconDeep))
                }
                // 救急車の十字
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.1, y: h * 0.78, width: 30, height: 30)), with: .color(Theme.red))
                ctx.fill(Path(CGRect(x: w * 0.1 + 12, y: h * 0.78 + 6, width: 6, height: 18)), with: .color(.white))
                ctx.fill(Path(CGRect(x: w * 0.1 + 6, y: h * 0.78 + 12, width: 18, height: 6)), with: .color(.white))
            case 1:
                // L 字の道を、指でなぞる見本
                let a = CGPoint(x: w * 0.15, y: h * 0.25), b = CGPoint(x: w * 0.75, y: h * 0.25), c = CGPoint(x: w * 0.75, y: h * 0.8)
                var road = Path()
                road.move(to: a)
                road.addLine(to: b)
                road.addLine(to: c)
                ctx.stroke(road, with: .color(Theme.snowShade), style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
                let k = min(1, t * 1.3)
                let total = (b.x - a.x) + (c.y - b.y)
                let d = total * k
                let p = d <= (b.x - a.x) ? CGPoint(x: a.x + d, y: a.y) : CGPoint(x: b.x, y: b.y + (d - (b.x - a.x)))
                var done = Path()
                done.move(to: a)
                if d <= (b.x - a.x) { done.addLine(to: p) } else { done.addLine(to: b); done.addLine(to: p) }
                ctx.stroke(done, with: .color(Theme.asphalt), style: StrokeStyle(lineWidth: 24, lineCap: .round, lineJoin: .round))
                ctx.stroke(done, with: .color(Theme.beacon), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                // 指
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)), with: .color(Theme.beacon.opacity(0.3)))
                ctx.draw(Text(Image(systemName: "hand.point.up.left.fill")).font(.system(size: 30)).foregroundStyle(Theme.ink), at: CGPoint(x: p.x + 14, y: p.y + 22))
                // 車庫と給油所
                ctx.fill(Path(roundedRect: CGRect(x: a.x - 34, y: a.y - 18, width: 28, height: 36), cornerRadius: 4), with: .color(Theme.asphaltWet))
                ctx.draw(Text(Image(systemName: "fuelpump.fill")).font(.system(size: 20)).foregroundStyle(Theme.beaconDeep), at: CGPoint(x: c.x + 36, y: c.y))
                // 燃料計
                let gauge = CGRect(x: w * 0.12, y: h * 0.82, width: w * 0.42, height: 10)
                ctx.fill(Path(roundedRect: gauge, cornerRadius: 5), with: .color(Theme.snowShade))
                ctx.fill(Path(roundedRect: CGRect(x: gauge.minX, y: gauge.minY, width: gauge.width * (1 - k * 0.7), height: 10), cornerRadius: 5), with: .color(Theme.beaconDeep))
            default:
                // 1:00 にかいた道と 5:00 にかいた道。朝には片方だけ通れる
                let rows: [(String, Double)] = [("1:00", 0.92), ("5:00", 0.28)]
                for (i, row) in rows.enumerated() {
                    let y = h * (0.3 + CGFloat(i) * 0.38)
                    let road = CGRect(x: w * 0.25, y: y - 18, width: w * 0.62, height: 36)
                    ctx.fill(Path(roundedRect: road, cornerRadius: 18), with: .color(Theme.asphalt))
                    let cover = row.1 * min(1, t * 1.4)
                    ctx.fill(Path(roundedRect: road, cornerRadius: 18), with: .color(Theme.snow.opacity(cover)))
                    ctx.draw(Text(row.0).font(Theme.clock(18)).foregroundStyle(Theme.ink), at: CGPoint(x: w * 0.13, y: y))
                    let ok = row.1 < 0.5
                    if t > 0.7 {
                        ctx.draw(Text(Image(systemName: ok ? "figure.walk" : "xmark")).font(.system(size: 20, weight: .bold)).foregroundStyle(ok ? Theme.beaconDeep : Theme.red), at: CGPoint(x: road.maxX - 22, y: y))
                    }
                }
                ctx.draw(Text(tr("朝 7:00 の道", "Roads at 7:00")).font(Theme.label(13, .bold)).foregroundStyle(Theme.inkSoft), at: CGPoint(x: w * 0.56, y: h * 0.1))
            }
        }
        .accessibilityHidden(true)
    }
}
