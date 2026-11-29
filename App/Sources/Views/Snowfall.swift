import SwiftUI

/// 降る雪（150 粒まで。止めている間・シートの間・撮影では描き直さない）
struct Snowfall: View {
    let paused: Bool
    var heavy = true

    private struct Flake {
        let x: Double
        let speed: Double
        let size: Double
        let sway: Double
        let phase: Double
    }

    private static let flakes: [Flake] = {
        var rng = SeededRandom(seed: 2026)
        return (0..<120).map { _ in
            Flake(x: rng.unit(), speed: 0.05 + rng.unit() * 0.07, size: 1.2 + rng.unit() * 2.4, sway: 6 + rng.unit() * 14, phase: rng.unit() * 6.28)
        }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: paused)) { tl in
            Canvas { ctx, size in
                let t = paused ? 12.0 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
                let count = heavy ? Snowfall.flakes.count : Snowfall.flakes.count / 3
                for f in Snowfall.flakes.prefix(count) {
                    let y = (f.phase / 6.28 + t * f.speed).truncatingRemainder(dividingBy: 1) * (size.height + 20) - 10
                    let x = f.x * size.width + sin(t * 0.8 + f.phase) * f.sway
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: f.size, height: f.size)), with: .color(.white.opacity(0.85)))
                }
            }
        }
    }
}

/// 夜空の星（夜明けに消える）
struct StarField: View {
    let minute: Double

    private static let stars: [(Double, Double, Double)] = {
        var rng = SeededRandom(seed: 77)
        return (0..<40).map { _ in (rng.unit(), rng.unit() * 0.35, 0.6 + rng.unit() * 1.4) }
    }()

    var body: some View {
        let fade = max(0, min(1, 1 - (minute - 300) / 90))
        Canvas { ctx, size in
            guard fade > 0.02 else { return }
            for (x, y, r) in StarField.stars {
                ctx.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height, width: r, height: r)), with: .color(.white.opacity(0.55 * fade)))
            }
        }
    }
}
