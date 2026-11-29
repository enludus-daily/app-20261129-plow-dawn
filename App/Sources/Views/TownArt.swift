import SwiftUI

/// 地図に描くもの（画面の状態から作る。Canvas はこれだけを見る）
struct MapState {
    var night: Night
    var outcome: Outcome
    var plan: Plan
    var plow: Int
    var minute: Double
    var phase: Phase
    var walk: Double
    /// 引いている間の色分け（朝まで持つマスか）
    var showForecast: Bool
    var beaconOn: Bool
    /// 朝に歩く道（家ごと。行けなければ nil）。毎こま探し直さないよう、朝になったときに 1 回だけ作る
    var paths: [[Cell]?] = []
}

/// 真上から見た雪の町（自作の Canvas）。道は角を丸めてつなぎ、雪の深さで白く埋まる
struct TownCanvas: View {
    let state: MapState

    var body: some View {
        Canvas(rendersAsynchronously: false) { ctx, size in
            let s = min(size.width / CGFloat(Town.cols), size.height / CGFloat(Town.rows))
            let ox = (size.width - s * CGFloat(Town.cols)) / 2
            let oy = (size.height - s * CGFloat(Town.rows)) / 2
            let painter = TownPainter(state: state, s: s, ox: ox, oy: oy)
            painter.draw(&ctx, size: size)
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let town = state.night.town
        return trf("%@の地図。家 %d 軒、%d 人。", "Map of %@. %d houses, %d people.", TownNames.name(town.index), town.houses.count, town.totalPeople)
    }
}

/// 地図の座標
struct MapGeometry {
    let s: CGFloat
    let ox: CGFloat
    let oy: CGFloat

    init(size: CGSize) {
        s = min(size.width / CGFloat(Town.cols), size.height / CGFloat(Town.rows))
        ox = (size.width - s * CGFloat(Town.cols)) / 2
        oy = (size.height - s * CGFloat(Town.rows)) / 2
    }

    func center(_ c: Cell) -> CGPoint { CGPoint(x: ox + (CGFloat(c.x) + 0.5) * s, y: oy + (CGFloat(c.y) + 0.5) * s) }
    func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + (CGFloat(x) + 0.5) * s, y: oy + (CGFloat(y) + 0.5) * s) }

    func cell(at p: CGPoint) -> Cell? {
        let x = Int(floor((p.x - ox) / s)), y = Int(floor((p.y - oy) / s))
        guard x >= 0, y >= 0, x < Town.cols, y < Town.rows else { return nil }
        return Cell(x, y)
    }
}

struct TownPainter {
    let state: MapState
    let s: CGFloat
    let ox: CGFloat
    let oy: CGFloat

    var town: Town { state.night.town }
    var m: Int { Int(state.minute) }

    func rect(_ c: Cell) -> CGRect { CGRect(x: ox + CGFloat(c.x) * s, y: oy + CGFloat(c.y) * s, width: s, height: s) }
    func center(_ c: Cell) -> CGPoint { CGPoint(x: ox + (CGFloat(c.x) + 0.5) * s, y: oy + (CGFloat(c.y) + 0.5) * s) }

    func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        let full = CGRect(x: ox, y: oy, width: s * CGFloat(Town.cols), height: s * CGFloat(Town.rows))
        ctx.fill(Path(roundedRect: full, cornerRadius: Theme.radiusM, style: .continuous), with: .color(Theme.snow))
        ctx.clip(to: Path(roundedRect: full, cornerRadius: Theme.radiusM, style: .continuous))
        drawYards(&ctx)
        drawWater(&ctx)
        drawRoads(&ctx)
        drawBuildings(&ctx)
        drawRoute(&ctx)
        // 夜の暗さ（灯りはこのあとに描いて、暗さの上で光らせる）
        let dark = Theme.darkness(state.minute)
        if dark > 0.01 { ctx.fill(Path(full), with: .color(Color(hex: 0x2A3F6E).opacity(dark))) }
        let dawn = max(0, min(1, (state.minute - 330) / 90))
        if dawn > 0.01 { ctx.fill(Path(full), with: .color(Theme.dawnPink.opacity(0.22 * dawn))) }
        drawLights(&ctx, dark: dark)
        drawAmbulance(&ctx)
        drawPlows(&ctx, dark: dark)
        drawPeople(&ctx)
    }

    // MARK: 庭・木・公園

    func drawYards(_ ctx: inout GraphicsContext) {
        for c in town.allCells where town.at(c) == .block {
            let r = rect(c)
            let kind = town.decor[town.idx(c)]
            switch kind {
            case 1: drawTree(&ctx, at: CGPoint(x: r.midX - s * 0.12, y: r.midY - s * 0.08), r: s * 0.2)
                drawTree(&ctx, at: CGPoint(x: r.midX + s * 0.18, y: r.midY + s * 0.16), r: s * 0.15)
            case 3:
                // 公園：雪だるま
                let b = CGPoint(x: r.midX, y: r.midY + s * 0.08)
                ctx.fill(Path(ellipseIn: CGRect(x: b.x - s * 0.16, y: b.y - s * 0.16, width: s * 0.32, height: s * 0.32)), with: .color(Color.white))
                ctx.stroke(Path(ellipseIn: CGRect(x: b.x - s * 0.16, y: b.y - s * 0.16, width: s * 0.32, height: s * 0.32)), with: .color(Theme.snowDeep), lineWidth: 1)
                ctx.fill(Path(ellipseIn: CGRect(x: b.x - s * 0.1, y: b.y - s * 0.36, width: s * 0.2, height: s * 0.2)), with: .color(Color.white))
                ctx.stroke(Path(ellipseIn: CGRect(x: b.x - s * 0.1, y: b.y - s * 0.36, width: s * 0.2, height: s * 0.2)), with: .color(Theme.snowDeep), lineWidth: 1)
                ctx.fill(Path(ellipseIn: CGRect(x: b.x - s * 0.025, y: b.y - s * 0.28, width: s * 0.05, height: s * 0.05)), with: .color(Theme.beacon))
            default: break
            }
        }
    }

    /// 真上から見た木：丸い葉のかたまりに雪が乗る
    func drawTree(_ ctx: inout GraphicsContext, at p: CGPoint, r: CGFloat) {
        let green = Color(hex: 0x5A8A76)
        let parts: [(CGFloat, CGFloat, CGFloat)] = [(-0.35, 0.1, 0.62), (0.35, 0.15, 0.6), (0, -0.3, 0.66)]
        for (dx, dy, k) in parts {
            let c = CGRect(x: p.x + dx * r - r * k + r * 0.12, y: p.y + dy * r - r * k + r * 0.2, width: r * k * 2, height: r * k * 2)
            ctx.fill(Path(ellipseIn: c), with: .color(Theme.snowDeep.opacity(0.45)))
        }
        for (dx, dy, k) in parts {
            let c = CGRect(x: p.x + dx * r - r * k, y: p.y + dy * r - r * k, width: r * k * 2, height: r * k * 2)
            ctx.fill(Path(ellipseIn: c), with: .color(green))
        }
        for (dx, dy, k) in parts {
            let c = CGRect(x: p.x + dx * r - r * k * 0.75, y: p.y + dy * r - r * k * 0.9, width: r * k * 1.3, height: r * k * 1.1)
            ctx.fill(Path(ellipseIn: c), with: .color(Color.white.opacity(0.92)))
        }
    }

    // MARK: 水

    func drawWater(_ ctx: inout GraphicsContext) {
        for c in town.allCells where town.at(c) == .water {
            var r = rect(c)
            // 岸につながる所だけ広げて、角を丸める
            r = r.insetBy(dx: -0.5, dy: -0.5)
            ctx.fill(Path(r), with: .color(Color(hex: 0x3B5D86)))
            if (c.x + c.y) % 3 == 0 {
                let f = CGRect(x: r.minX + s * 0.2, y: r.midY - s * 0.08, width: s * 0.34, height: s * 0.16)
                ctx.fill(Path(roundedRect: f, cornerRadius: s * 0.08), with: .color(Theme.ice.opacity(0.8)))
            }
            var wave = Path()
            wave.move(to: CGPoint(x: r.minX + s * 0.55, y: r.minY + s * 0.75))
            wave.addQuadCurve(to: CGPoint(x: r.minX + s * 0.85, y: r.minY + s * 0.75), control: CGPoint(x: r.minX + s * 0.7, y: r.minY + s * 0.66))
            ctx.stroke(wave, with: .color(Color.white.opacity(0.35)), lineWidth: 1)
        }
        // 岸の雪の縁（丸めて）
        for c in town.allCells where town.at(c) == .water {
            for (n, edge) in zip(c.neighbors, 0..<4) where town.inside(n) && town.at(n) != .water {
                let r = rect(c)
                let band: CGRect
                switch edge {
                case 0: band = CGRect(x: r.minX, y: r.minY - s * 0.06, width: s, height: s * 0.14)
                case 1: band = CGRect(x: r.maxX - s * 0.08, y: r.minY, width: s * 0.14, height: s)
                case 2: band = CGRect(x: r.minX, y: r.maxY - s * 0.08, width: s, height: s * 0.14)
                default: band = CGRect(x: r.minX - s * 0.06, y: r.minY, width: s * 0.14, height: s)
                }
                ctx.fill(Path(roundedRect: band, cornerRadius: s * 0.07), with: .color(Color.white.opacity(0.85)))
            }
        }
    }

    // MARK: 道

    /// 道の形（マスの中の丸い四角＋隣の道へのつなぎ）。角は丸くつながる
    func roadShape(_ c: Cell, inset: CGFloat) -> Path {
        let r = rect(c)
        let core = r.insetBy(dx: s * inset, dy: s * inset)
        var p = Path(roundedRect: core, cornerRadius: s * (0.5 - inset), style: .continuous)
        for (n, dir) in zip(c.neighbors, 0..<4) where town.isRoad(n) {
            switch dir {
            case 0: p.addRect(CGRect(x: core.minX, y: r.minY, width: core.width, height: core.midY - r.minY))
            case 1: p.addRect(CGRect(x: core.midX, y: core.minY, width: r.maxX - core.midX, height: core.height))
            case 2: p.addRect(CGRect(x: core.minX, y: core.midY, width: core.width, height: r.maxY - core.midY))
            default: p.addRect(CGRect(x: r.minX, y: core.minY, width: core.midX - r.minX, height: core.height))
            }
        }
        return p
    }

    func drawRoads(_ ctx: inout GraphicsContext) {
        let roads = town.roadCells
        // 縁（雪の土手の影）
        for c in roads {
            ctx.fill(roadShape(c, inset: 0.06), with: .color(Theme.snowDeep.opacity(0.55)))
            ctx.fill(roadShape(c, inset: 0.1), with: .color(Theme.snowShade))
        }
        for c in roads {
            let snow = state.outcome.snow(c, at: m)
            let shape = roadShape(c, inset: 0.14)
            ctx.fill(shape, with: .color(Theme.asphalt))
            // 雪：深いほど白く。歩けない深さは真っ白に近い
            let cover: Double
            if town.at(c).alwaysClear { cover = 0 } else if snow <= Rules.light { cover = snow / Rules.light * 0.25 } else { cover = min(0.97, 0.45 + (snow - Rules.light) / (Rules.walkable - Rules.light) * 0.4 + (snow > Rules.walkable ? 0.1 : 0)) }
            if cover > 0 { ctx.fill(shape, with: .color(Color(hex: 0xE2EAF4).opacity(cover))) }
            // 吹きだまり（波の線）
            if town.driftAt(c) > 1.1 && !town.at(c).alwaysClear {
                let r = rect(c)
                for k in 0..<2 {
                    var w = Path()
                    let y = r.minY + s * (0.38 + CGFloat(k) * 0.24)
                    w.move(to: CGPoint(x: r.minX + s * 0.26, y: y))
                    w.addCurve(to: CGPoint(x: r.maxX - s * 0.26, y: y), control1: CGPoint(x: r.midX - s * 0.1, y: y - s * 0.1), control2: CGPoint(x: r.midX + s * 0.1, y: y + s * 0.1))
                    ctx.stroke(w, with: .color(Theme.snowDeep.opacity(0.9)), lineWidth: max(1, s * 0.035))
                }
            }
            // 坂（山形の印）
            if town.at(c) == .hill {
                let r = rect(c)
                var v = Path()
                v.move(to: CGPoint(x: r.midX - s * 0.13, y: r.midY + s * 0.06))
                v.addLine(to: CGPoint(x: r.midX, y: r.midY - s * 0.08))
                v.addLine(to: CGPoint(x: r.midX + s * 0.13, y: r.midY + s * 0.06))
                ctx.stroke(v, with: .color(cover > 0.5 ? Theme.inkSoft.opacity(0.55) : Theme.curb.opacity(0.8)), style: StrokeStyle(lineWidth: max(1.2, s * 0.05), lineCap: .round, lineJoin: .round))
            }
            // かいた直後の道は、両側に雪の土手
            if cover < 0.4 && !town.at(c).alwaysClear {
                let r = rect(c)
                for dot in 0..<3 {
                    let t = CGFloat(dot) / 2
                    let horizontal = town.isRoad(Cell(c.x - 1, c.y)) || town.isRoad(Cell(c.x + 1, c.y))
                    let p1 = horizontal ? CGPoint(x: r.minX + s * (0.2 + t * 0.6), y: r.minY + s * 0.17) : CGPoint(x: r.minX + s * 0.17, y: r.minY + s * (0.2 + t * 0.6))
                    let p2 = horizontal ? CGPoint(x: p1.x, y: r.maxY - s * 0.17) : CGPoint(x: r.maxX - s * 0.17, y: p1.y)
                    for p in [p1, p2] {
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.06, y: p.y - s * 0.04, width: s * 0.12, height: s * 0.08)), with: .color(Color.white.opacity(0.9)))
                    }
                }
            }
        }
    }

    // MARK: 建物

    func drawBuildings(_ ctx: inout GraphicsContext) {
        for h in town.houses { drawHouse(&ctx, h) }
        for (g, c) in town.goals { drawGoal(&ctx, g, at: c) }
        drawDepot(&ctx, town.depot)
        for g in town.gas { drawGas(&ctx, g) }
    }

    /// 家（真上から見た寄棟の屋根。上下の面に雪が乗り、左右の面に屋根の色が見える）
    func drawHouse(_ ctx: inout GraphicsContext, _ h: House) {
        let r = rect(h.cell).insetBy(dx: s * 0.1, dy: s * 0.12)
        let roof = Theme.roofs[h.roof % Theme.roofs.count]
        ctx.fill(Path(roundedRect: r.offsetBy(dx: s * 0.05, dy: s * 0.06), cornerRadius: s * 0.06), with: .color(Theme.snowDeep.opacity(0.65)))
        ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.06), with: .color(roof))
        let inset = r.height * 0.42
        let ridgeL = CGPoint(x: r.minX + inset, y: r.midY), ridgeR = CGPoint(x: r.maxX - inset, y: r.midY)
        var top = Path()
        top.move(to: CGPoint(x: r.minX + 1, y: r.minY + 1))
        top.addLine(to: CGPoint(x: r.maxX - 1, y: r.minY + 1))
        top.addLine(to: ridgeR)
        top.addLine(to: ridgeL)
        top.closeSubpath()
        ctx.fill(top, with: .color(Color.white.opacity(0.96)))
        var bottom = Path()
        bottom.move(to: CGPoint(x: r.minX + 1, y: r.maxY - 1))
        bottom.addLine(to: CGPoint(x: r.maxX - 1, y: r.maxY - 1))
        bottom.addLine(to: ridgeR)
        bottom.addLine(to: ridgeL)
        bottom.closeSubpath()
        ctx.fill(bottom, with: .color(Theme.snowSoft))
        var ridge = Path()
        ridge.move(to: ridgeL)
        ridge.addLine(to: ridgeR)
        ctx.stroke(ridge, with: .color(roof), lineWidth: max(1.2, s * 0.05))
        // 人の数（目的地の色の点）
        let dotW = s * 0.085
        let start = r.midX - CGFloat(h.people) * dotW * 0.62
        for i in 0..<h.people {
            let px = start + CGFloat(i) * dotW * 1.25
            ctx.fill(Path(ellipseIn: CGRect(x: px, y: r.maxY - s * 0.15, width: dotW, height: dotW)), with: .color(goalColor(h.goal)))
        }
    }

    func goalColor(_ g: Goal) -> Color {
        switch g {
        case .station: Theme.beaconDeep
        case .school: Color(hex: 0x3E7CB1)
        case .hospital: Theme.red
        }
    }

    func drawGoal(_ ctx: inout GraphicsContext, _ g: Goal, at c: Cell) {
        let r = rect(c).insetBy(dx: s * 0.06, dy: s * 0.06)
        ctx.fill(Path(roundedRect: r.offsetBy(dx: s * 0.04, dy: s * 0.05), cornerRadius: s * 0.1), with: .color(Theme.snowDeep.opacity(0.6)))
        switch g {
        case .station:
            ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.1), with: .color(Color(hex: 0x5B6B84)))
            // 線路
            for k in 0..<2 {
                let y = r.minY + r.height * (0.32 + CGFloat(k) * 0.36)
                var rail = Path()
                rail.move(to: CGPoint(x: r.minX + s * 0.06, y: y))
                rail.addLine(to: CGPoint(x: r.maxX - s * 0.06, y: y))
                ctx.stroke(rail, with: .color(Theme.curb.opacity(0.9)), lineWidth: max(1, s * 0.04))
            }
            for k in 0..<5 {
                let x = r.minX + s * 0.1 + CGFloat(k) * (r.width - s * 0.2) / 4
                var tie = Path()
                tie.move(to: CGPoint(x: x, y: r.minY + r.height * 0.24))
                tie.addLine(to: CGPoint(x: x, y: r.minY + r.height * 0.76))
                ctx.stroke(tie, with: .color(Theme.curb.opacity(0.5)), lineWidth: max(1, s * 0.03))
            }
        case .school:
            ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.1), with: .color(Color(hex: 0xD9C9A8)))
            ctx.fill(Path(roundedRect: r.insetBy(dx: s * 0.07, dy: s * 0.07), cornerRadius: s * 0.07), with: .color(Color.white.opacity(0.92)))
            // 時計
            let clock = CGRect(x: r.midX - s * 0.13, y: r.midY - s * 0.13, width: s * 0.26, height: s * 0.26)
            ctx.fill(Path(ellipseIn: clock), with: .color(Color(hex: 0x3E7CB1)))
            var hands = Path()
            hands.move(to: CGPoint(x: clock.midX, y: clock.midY))
            hands.addLine(to: CGPoint(x: clock.midX, y: clock.minY + s * 0.05))
            hands.move(to: CGPoint(x: clock.midX, y: clock.midY))
            hands.addLine(to: CGPoint(x: clock.maxX - s * 0.06, y: clock.midY))
            ctx.stroke(hands, with: .color(.white), lineWidth: max(1, s * 0.03))
        case .hospital:
            ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.1), with: .color(Color(hex: 0xC9D6E3)))
            ctx.fill(Path(roundedRect: r.insetBy(dx: s * 0.07, dy: s * 0.07), cornerRadius: s * 0.07), with: .color(Color.white))
            let w = s * 0.1, l = s * 0.34
            ctx.fill(Path(CGRect(x: r.midX - w / 2, y: r.midY - l / 2, width: w, height: l)), with: .color(Theme.red))
            ctx.fill(Path(CGRect(x: r.midX - l / 2, y: r.midY - w / 2, width: l, height: w)), with: .color(Theme.red))
        }
    }

    func drawDepot(_ ctx: inout GraphicsContext, _ c: Cell) {
        let r = rect(c).insetBy(dx: s * 0.08, dy: s * 0.08)
        ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.08), with: .color(Theme.asphaltWet))
        // シャッターの縞
        for k in 0..<4 {
            let y = r.minY + s * 0.14 + CGFloat(k) * s * 0.14
            var line = Path()
            line.move(to: CGPoint(x: r.minX + s * 0.1, y: y))
            line.addLine(to: CGPoint(x: r.maxX - s * 0.1, y: y))
            ctx.stroke(line, with: .color(Theme.beacon.opacity(0.8)), lineWidth: max(1, s * 0.04))
        }
    }

    func drawGas(_ ctx: inout GraphicsContext, _ c: Cell) {
        let r = rect(c).insetBy(dx: s * 0.1, dy: s * 0.1)
        ctx.fill(Path(roundedRect: r, cornerRadius: s * 0.1), with: .color(Theme.beaconPaper))
        ctx.stroke(Path(roundedRect: r, cornerRadius: s * 0.1), with: .color(Theme.beacon), lineWidth: max(1, s * 0.05))
        // 給油機
        let pump = CGRect(x: r.midX - s * 0.1, y: r.midY - s * 0.15, width: s * 0.2, height: s * 0.3)
        ctx.fill(Path(roundedRect: pump, cornerRadius: s * 0.04), with: .color(Theme.beaconDeep))
        ctx.fill(Path(CGRect(x: pump.minX + s * 0.04, y: pump.minY + s * 0.05, width: pump.width - s * 0.08, height: s * 0.08)), with: .color(Theme.beaconPaper))
        var hose = Path()
        hose.move(to: CGPoint(x: pump.maxX, y: pump.minY + s * 0.08))
        hose.addQuadCurve(to: CGPoint(x: pump.maxX + s * 0.06, y: pump.maxY), control: CGPoint(x: pump.maxX + s * 0.12, y: pump.midY))
        ctx.stroke(hose, with: .color(Theme.ink), lineWidth: max(1, s * 0.03))
    }

    // MARK: 道順

    func drawRoute(_ ctx: inout GraphicsContext) {
        for (i, route) in state.plan.routes.enumerated() where route.count > 1 {
            let mine = i == state.plow
            let color = i == 0 ? Theme.beacon : Color(hex: 0x3E7CB1)
            let trip = state.outcome.trips.indices.contains(i) ? state.outcome.trips[i] : Trip()
            let width = max(2.5, s * (mine ? 0.16 : 0.1))
            for k in 1..<route.count {
                var seg = Path()
                seg.move(to: center(route[k - 1]))
                seg.addLine(to: center(route[k]))
                let reached = k - 1 < trip.steps.count
                let holds = reached && state.outcome.walkable(route[k], at: Rules.dawn)
                let done = reached && Double(trip.steps[k - 1].minute) <= state.minute
                if state.phase == .plan {
                    if !reached {
                        ctx.stroke(seg, with: .color(Theme.red.opacity(0.75)), style: StrokeStyle(lineWidth: width * 0.6, lineCap: .round, dash: [s * 0.12, s * 0.12]))
                    } else if state.showForecast && !holds {
                        ctx.stroke(seg, with: .color(Theme.buried.opacity(mine ? 0.95 : 0.6)), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [s * 0.2, s * 0.12]))
                    } else {
                        ctx.stroke(seg, with: .color(color.opacity(mine ? 0.92 : 0.55)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                    }
                } else if !done {
                    ctx.stroke(seg, with: .color(color.opacity(0.35)), style: StrokeStyle(lineWidth: width * 0.5, lineCap: .round, dash: [s * 0.1, s * 0.1]))
                }
            }
            // 道順の終わりの印
            if state.phase == .plan, let last = route.last, mine {
                let p = center(last)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.17, y: p.y - s * 0.17, width: s * 0.34, height: s * 0.34)), with: .color(Color.white))
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - s * 0.17, y: p.y - s * 0.17, width: s * 0.34, height: s * 0.34)), with: .color(color), lineWidth: max(2, s * 0.06))
            }
        }
    }

    // MARK: 灯り

    func drawLights(_ ctx: inout GraphicsContext, dark: Double) {
        guard dark > 0.02 else { return }
        let glow = dark / 0.2
        // 家の窓
        for h in town.houses {
            let r = rect(h.cell)
            let p = CGPoint(x: r.minX + s * 0.3, y: r.minY + s * 0.62)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.22, y: p.y - s * 0.22, width: s * 0.44, height: s * 0.44)), with: .color(Theme.window.opacity(0.18 * glow)))
            ctx.fill(Path(roundedRect: CGRect(x: p.x - s * 0.05, y: p.y - s * 0.04, width: s * 0.1, height: s * 0.08), cornerRadius: 1), with: .color(Theme.window.opacity(0.95 * glow)))
        }
        // 街灯（交差点のいくつか）
        for c in town.roadCells where town.roadNeighbors(c).count >= 3 && (c.x + c.y) % 2 == 0 {
            let r = rect(c)
            let p = CGPoint(x: r.minX + s * 0.12, y: r.minY + s * 0.12)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.45, y: p.y - s * 0.45, width: s * 0.9, height: s * 0.9)), with: .color(Theme.lamp.opacity(0.13 * glow)))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.05, y: p.y - s * 0.05, width: s * 0.1, height: s * 0.1)), with: .color(Theme.lamp.opacity(glow)))
        }
        // 駅・病院の灯り
        for (_, c) in town.goals {
            let p = center(c)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.6, y: p.y - s * 0.6, width: s * 1.2, height: s * 1.2)), with: .color(Theme.window.opacity(0.1 * glow)))
        }
    }

    // MARK: 救急車

    func drawAmbulance(_ ctx: inout GraphicsContext) {
        let amb = state.night.ambulance
        guard town.houses.indices.contains(amb.house) else { return }
        let r = rect(town.houses[amb.house].cell)
        let called = state.minute >= Double(amb.minute)
        let badge = CGRect(x: r.maxX - s * 0.36, y: r.minY - s * 0.04, width: s * 0.4, height: s * 0.4)
        ctx.fill(Path(ellipseIn: badge), with: .color(called ? Theme.red : Color.white))
        ctx.stroke(Path(ellipseIn: badge), with: .color(Theme.red), lineWidth: max(1, s * 0.04))
        let w = s * 0.07, l = s * 0.24
        let crossColor = called ? Color.white : Theme.red
        ctx.fill(Path(CGRect(x: badge.midX - w / 2, y: badge.midY - l / 2, width: w, height: l)), with: .color(crossColor))
        ctx.fill(Path(CGRect(x: badge.midX - l / 2, y: badge.midY - w / 2, width: l, height: w)), with: .color(crossColor))
    }

    // MARK: 除雪車

    func drawPlows(_ ctx: inout GraphicsContext, dark: Double) {
        for (i, route) in state.plan.routes.enumerated() {
            let dep = state.plan.departures.indices.contains(i) ? state.plan.departures[i] : 0
            let pos: (x: Double, y: Double, moving: Bool)
            var heading = Cell(0, 1)
            if state.phase == .plan || route.count <= 1 {
                pos = (Double(town.depot.x), Double(town.depot.y), false)
                if route.count > 1 { heading = Cell(route[1].x - route[0].x, route[1].y - route[0].y) }
            } else {
                pos = state.outcome.plowPosition(i, route: route, departure: dep, at: state.minute)
                let steps = state.outcome.trips.indices.contains(i) ? state.outcome.trips[i].steps : []
                var prev = route[0]
                for st in steps {
                    if Double(st.minute) > state.minute { heading = Cell(st.cell.x - prev.x, st.cell.y - prev.y); break }
                    heading = Cell(st.cell.x - prev.x, st.cell.y - prev.y)
                    prev = st.cell
                }
            }
            if state.phase == .plan && route.count <= 1 && i > 0 { continue }
            let p = CGPoint(x: ox + (CGFloat(pos.x) + 0.5) * s, y: oy + (CGFloat(pos.y) + 0.5) * s)
            let angle = atan2(Double(heading.y), Double(heading.x))
            var g = ctx
            g.translateBy(x: p.x, y: p.y)
            g.rotate(by: .radians(angle))
            let body = i == 0 ? Theme.beacon : Color(hex: 0x3E7CB1)
            let L = s * 0.62, W = s * 0.4
            // 影
            g.fill(Path(roundedRect: CGRect(x: -L / 2 + 2, y: -W / 2 + 3, width: L, height: W), cornerRadius: s * 0.08), with: .color(Theme.nightDeep.opacity(0.25)))
            // 車体
            g.fill(Path(roundedRect: CGRect(x: -L / 2, y: -W / 2, width: L, height: W), cornerRadius: s * 0.08), with: .color(body))
            // 運転席
            g.fill(Path(roundedRect: CGRect(x: L * 0.02, y: -W * 0.36, width: L * 0.28, height: W * 0.72), cornerRadius: s * 0.04), with: .color(Theme.ink.opacity(0.85)))
            // 前のブレード（斜め）
            var blade = Path()
            blade.move(to: CGPoint(x: L / 2 + s * 0.04, y: -W * 0.75))
            blade.addLine(to: CGPoint(x: L / 2 + s * 0.13, y: W * 0.75))
            g.stroke(blade, with: .color(Color(hex: 0xB9C2CF)), style: StrokeStyle(lineWidth: max(2, s * 0.09), lineCap: .round))
            // 回転灯（ゆっくり点滅）
            let on = state.beaconOn || state.phase == .plan
            let lightP = CGPoint(x: -L * 0.1, y: 0)
            if on {
                g.fill(Path(ellipseIn: CGRect(x: lightP.x - s * 0.34, y: lightP.y - s * 0.34, width: s * 0.68, height: s * 0.68)), with: .color(Theme.beaconGlow.opacity(0.18 + dark * 0.6)))
            }
            g.fill(Path(ellipseIn: CGRect(x: lightP.x - s * 0.07, y: lightP.y - s * 0.07, width: s * 0.14, height: s * 0.14)), with: .color(on ? Color(hex: 0xFFF1D6) : Theme.beaconDeep))
        }
    }

    // MARK: 朝の人

    func drawPeople(_ ctx: inout GraphicsContext) {
        guard state.phase == .morning || state.phase == .done else { return }
        let t = state.walk
        for (hi, h) in town.houses.enumerated() {
            let color = goalColor(h.goal)
            if state.paths.indices.contains(hi), let path = state.paths[hi], path.count >= 1 {
                let points = [center(h.cell)] + path.map(center) + [center(town.goals[h.goal] ?? h.cell)]
                for k in 0..<min(h.people, 3) {
                    let local = max(0, min(1, t * 1.25 - Double(k) * 0.08 - Double(hi % 4) * 0.02))
                    let p = along(points, local)
                    let dot = CGRect(x: p.x - s * 0.08 + CGFloat(k) * s * 0.05, y: p.y - s * 0.08, width: s * 0.16, height: s * 0.16)
                    ctx.fill(Path(ellipseIn: dot), with: .color(color))
                    ctx.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: max(1, s * 0.03))
                }
            } else {
                // 雪で出られない：家の前で止まる
                let r = rect(h.cell)
                let p = CGPoint(x: r.midX, y: r.maxY - s * 0.05)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.08, y: p.y - s * 0.08, width: s * 0.16, height: s * 0.16)), with: .color(Theme.buried))
                if t > 0.5 {
                    let bubble = CGRect(x: p.x + s * 0.02, y: p.y - s * 0.42, width: s * 0.34, height: s * 0.24)
                    ctx.fill(Path(roundedRect: bubble, cornerRadius: s * 0.1), with: .color(.white))
                    for d in 0..<3 {
                        ctx.fill(Path(ellipseIn: CGRect(x: bubble.minX + s * 0.06 + CGFloat(d) * s * 0.08, y: bubble.midY - s * 0.025, width: s * 0.05, height: s * 0.05)), with: .color(Theme.inkSoft))
                    }
                }
            }
        }
    }

    func along(_ pts: [CGPoint], _ t: Double) -> CGPoint {
        guard pts.count > 1 else { return pts.first ?? .zero }
        var lengths: [CGFloat] = []
        var total: CGFloat = 0
        for i in 1..<pts.count {
            let d = hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
            lengths.append(d)
            total += d
        }
        var target = total * CGFloat(t)
        for i in 1..<pts.count {
            let d = lengths[i - 1]
            if target <= d || i == pts.count - 1 {
                let k = d > 0 ? min(1, target / d) : 0
                return CGPoint(x: pts[i - 1].x + (pts[i].x - pts[i - 1].x) * k, y: pts[i - 1].y + (pts[i].y - pts[i - 1].y) * k)
            }
            target -= d
        }
        return pts.last ?? .zero
    }
}
