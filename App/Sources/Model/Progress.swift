import Foundation

/// 1 晩の記録
struct DayRecord: Codable, Equatable, Sendable {
    var arrived: Int
    var total: Int
    var stars: Int
    var ambulance: Bool
    var town: Int
}

/// 遊び方
enum RunKind: Equatable, Sendable {
    /// 今夜の町（日付で決まる）
    case daily(String)
    /// 過去の夜（Pro）
    case past(String)
    /// 町をえらんで練習
    case town(Int)

    var day: String? {
        switch self {
        case .daily(let d), .past(let d): d
        case .town: nil
        }
    }

    var isDaily: Bool { if case .daily = self { true } else { false } }
}

/// 夜の終わりの結果（結果のシートと記録に使う）
struct NightResult: Equatable, Sendable {
    var arrived: Int
    var total: Int
    var ambulance: Bool
    var fuelOut: Bool
    var town: Int
    var kind: RunKind
    /// 今夜の町の初めての出動（記録と連続日数に入る）
    var counts: Bool
    var streak = 0
    var newBest = false
    /// 家ごとの着いた・着かない（共有の絵に使う）
    var houses: [Bool] = []

    var share: Double { Double(arrived) / Double(max(1, total)) }
    var stars: Int { Scoring.stars(share: share, ambulance: ambulance) }
    var percent: Int { Int((share * 100).rounded()) }
}

/// 端末に残すもの（UserDefaults に JSON で 1 つ）。保存は 1 晩の終わりだけ
struct SaveData: Codable, Equatable, Sendable {
    var days: [String: DayRecord] = [:]
    /// 町ごとのいちばん良い星
    var townStars: [Int: Int] = [:]
    var streak = 0
    var bestStreak = 0
    var lastDaily: String?
    var tutorialDone = false
    /// これまでに朝へ届けた人の数
    var peopleTotal = 0
    var ambulanceTotal = 0

    var starsTotal: Int { townStars.values.reduce(0, +) }

    /// 日付が変わって、昨日を飛ばしていたら連続日数を 0 に戻す（責めない言い方は画面で）
    mutating func refreshStreak(today: String, yesterday: String) {
        guard let last = lastDaily else { return }
        if last != today && last != yesterday { streak = 0 }
    }

    /// 1 晩の結果を記録する。今夜の町の初めての出動なら連続日数を進める
    mutating func record(_ r: inout NightResult, today: String, yesterday: String) {
        let before = townStars[r.town] ?? 0
        if r.stars > before {
            townStars[r.town] = r.stars
            r.newBest = before > 0 || r.stars > 0
        }
        guard r.counts else { return }
        if let day = r.kind.day {
            days[day] = DayRecord(arrived: r.arrived, total: r.total, stars: r.stars, ambulance: r.ambulance, town: r.town)
        }
        peopleTotal += r.arrived
        if r.ambulance { ambulanceTotal += 1 }
        if r.kind.isDaily {
            if lastDaily == yesterday { streak += 1 } else if lastDaily != today { streak = 1 }
            lastDaily = today
            bestStreak = max(bestStreak, streak)
            r.streak = streak
        }
    }
}

/// 共有の文（答えが見えない形：家ごとに 🏠 着いた / ⬜ 着かない、星、救急車）
enum ShareText {
    static func make(_ r: NightResult, day: String?, townName: String) -> String {
        let stars = String(repeating: "★", count: r.stars) + String(repeating: "☆", count: 3 - r.stars)
        let row = r.houses.map { $0 ? "🟧" : "⬜️" }.joined()
        let amb = r.ambulance ? "🚑✓" : "🚑✗"
        let head = tr("ゆきかき夜明け", "Plow by Dawn") + " " + (day ?? townName)
        return "\(head)\n\(stars) \(r.percent)% \(amb)\n\(row)"
    }
}
