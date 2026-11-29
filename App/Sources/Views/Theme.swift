import SwiftUI

/// 雪の夜から夜明けへ変わる町（真上から）。白い雪・淡い青の影・家の窓の灯り・除雪車のオレンジの回転灯。
/// 色・書体・角丸・影はここだけで決める（app-quality-bar look.md）
enum Theme {
    // 雪（地）5 段
    static let snow = Color(hex: 0xF6F9FC)
    static let snowSoft = Color(hex: 0xE8EFF7)
    static let snowShade = Color(hex: 0xD3DFEC)
    static let snowDeep = Color(hex: 0xA9BDD6)
    static let ice = Color(hex: 0xC7DCEF)

    // 夜（文字・帯）
    static let ink = Color(hex: 0x1D2A40)
    static let inkSoft = Color(hex: 0x4A5A74)
    static let night = Color(hex: 0x1A2640)
    static let nightDeep = Color(hex: 0x111A2E)
    static let nightLine = Color(hex: 0x33435F)

    // 除雪車の回転灯（差し色。小さな点と主なボタンだけ）5 段
    static let beacon = Color(hex: 0xFF8A2A)
    static let beaconDeep = Color(hex: 0xC95F12)
    static let beaconSoft = Color(hex: 0xFFE4CC)
    static let beaconPaper = Color(hex: 0xFFF5EC)
    static let beaconGlow = Color(hex: 0xFFB36B)

    // 窓の灯り・街灯
    static let window = Color(hex: 0xFFD47E)
    static let lamp = Color(hex: 0xFFE9B0)

    // 道
    static let asphalt = Color(hex: 0x3A4253)
    static let asphaltWet = Color(hex: 0x4D5770)
    static let curb = Color(hex: 0xEEF3F9)

    // 夜明け
    static let dawnPink = Color(hex: 0xF7C6C7)
    static let dawnGold = Color(hex: 0xFFE1B5)

    // 意味のある小さな点
    static let red = Color(hex: 0xE5484D)
    static let ok = Color(hex: 0x2FA37A)
    static let buried = Color(hex: 0x8A9CB8)

    // 屋根の色（家ごと）
    static let roofs: [Color] = [Color(hex: 0xB65A4A), Color(hex: 0x4F6E91), Color(hex: 0x6F8B5E), Color(hex: 0x8A6A9E)]

    // 角丸 3 段
    static let radiusS: CGFloat = 8
    static let radiusM: CGFloat = 14
    static let radiusL: CGFloat = 22

    // 書体：題字と数字は細長い太字（道路標識・除雪車の計器）、時計は等幅、本文はふつう
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight).width(.condensed) }
    static func clock(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .monospaced) }
    static func body(_ size: CGFloat = 14, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }

    /// 時刻で変わる空の色（0:00 の紺 → 5:00 の藍 → 7:00 の桃色）
    static func sky(_ minute: Double) -> Color {
        let t = max(0, min(1, (minute - 300) / 120))
        if t <= 0 { return night }
        return Color(red: lerp(0.10, 0.97, t), green: lerp(0.15, 0.78, t), blue: lerp(0.25, 0.78, t))
    }

    /// 地図にかける夜の暗さ（0〜0.2）。雪の白さが沈まないよう浅めにし、夜らしさは灯りで出す
    static func darkness(_ minute: Double) -> Double {
        let t = max(0, min(1, (minute - 240) / 180))
        return 0.2 * (1 - t)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// 押すと少し沈むボタン（雪の上の計器のボタン：下だけ厚い）
struct PressStyle: ButtonStyle {
    var fill: Color = Theme.snow
    var ink: Color = Theme.ink
    var edge: Color = Theme.snowDeep
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(ink)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                    .fill(fill)
                    .shadow(color: edge, radius: 0, y: configuration.isPressed ? 1 : 3)
            )
            .offset(y: configuration.isPressed ? 2 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 主なボタン（回転灯のオレンジ）
struct BeaconStyle: ButtonStyle {
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(enabled ? Color.white : Theme.inkSoft)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                    .fill(enabled ? Theme.beaconDeep : Theme.snowShade)
                    .shadow(color: enabled ? Color(hex: 0x8E400B) : Theme.snowDeep, radius: 0, y: configuration.isPressed ? 1 : 4)
            )
            .offset(y: configuration.isPressed ? 3 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 雪の積もった板（パネル）。上の縁に雪が乗る
struct SnowPanel: ViewModifier {
    var dark = false
    func body(content: Content) -> some View {
        content
            .background(
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous)
                        .fill(dark ? Theme.night : Theme.snow)
                    SnowCap().fill(dark ? Theme.snowSoft.opacity(0.9) : Color.white)
                        .frame(height: 10)
                        .padding(.horizontal, 6)
                        .offset(y: -4)
                }
                .shadow(color: Theme.nightDeep.opacity(0.14), radius: 10, y: 5)
                .allowsHitTesting(false)
            )
    }
}

extension View {
    func snowPanel(dark: Bool = false) -> some View { modifier(SnowPanel(dark: dark)) }
}

/// 板の上に積もった雪のふくらみ
struct SnowCap: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let bumps = max(3, Int(r.width / 46))
        let w = r.width / CGFloat(bumps)
        for i in 0..<bumps {
            let x0 = r.minX + CGFloat(i) * w
            let h = r.height * (i % 2 == 0 ? 1.0 : 0.7)
            p.addQuadCurve(to: CGPoint(x: x0 + w, y: r.maxY - h * 0.25), control: CGPoint(x: x0 + w / 2, y: r.maxY - h * 1.3))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
