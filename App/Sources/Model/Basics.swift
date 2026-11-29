import Foundation

/// 決まった種から同じ並びを出す乱数（毎日の町・雪の粒・紙吹雪を毎回同じにする）
struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }

    mutating func int(_ range: Range<Int>) -> Int {
        guard range.count > 0 else { return range.lowerBound }
        return range.lowerBound + Int(next() % UInt64(range.count))
    }
}

/// 日付の扱い（キーは yyyy-MM-dd）
enum Days {
    static func key(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    static func offset(_ date: Date, days: Int, calendar: Calendar) -> String {
        key(calendar.date(byAdding: .day, value: days, to: date) ?? date, calendar: calendar)
    }

    /// 文字列から種を作る（FNV-1a）
    static func seed(_ text: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in text.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100_0000_01b3
        }
        return h
    }
}

/// 時刻（夜 0:00 からの分）を「3:05」にする
enum Clock {
    static func text(_ minutes: Int) -> String {
        let m = max(0, minutes)
        return String(format: "%d:%02d", m / 60, m % 60)
    }
}

/// マス
struct Cell: Hashable, Codable, Sendable, Comparable {
    var x: Int
    var y: Int

    init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    var neighbors: [Cell] { [Cell(x, y - 1), Cell(x + 1, y), Cell(x, y + 1), Cell(x - 1, y)] }

    func isNext(to other: Cell) -> Bool { abs(x - other.x) + abs(y - other.y) == 1 }

    static func < (a: Cell, b: Cell) -> Bool { a.y == b.y ? a.x < b.x : a.y < b.y }
}
