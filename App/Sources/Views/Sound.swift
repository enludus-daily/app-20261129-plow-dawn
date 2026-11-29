import AVFoundation

/// 効果音（端末の中で作る。録音したファイルは持たない）。
/// 雪の夜の町：道を引くサク、押すコツ、除雪車のエンジン、給油のポン、救急車のサイレン、
/// 止まったときの低いブー、夜明けの鐘、うまくいったときの上がる音、全部つながったときのファンファーレ。
/// 消音スイッチに従い、ほかのアプリの音と混ぜる（.ambient）
@MainActor
final class SoundBox {
    static let shared = SoundBox()

    enum Cue: Hashable {
        case tick, tap, engine, refuel, siren, stuck, dawn, good, perfect
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var nextPlayer = 0
    private var prepared = false
    private let rate = 44_100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)

    /// 音量の段階：引く 0.2・押す 0.3・走る 0.5・知らせ 0.7・お祝い 0.8
    private func volume(_ cue: Cue) -> Float {
        switch cue {
        case .tick: 0.2
        case .tap: 0.3
        case .engine, .refuel: 0.5
        case .siren, .stuck, .dawn: 0.7
        case .good, .perfect: 0.8
        }
    }

    private func prepare() -> Bool {
        if prepared { return engine.isRunning || ((try? engine.start()) != nil) }
        guard let format else { return false }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        prepared = true
        return (try? engine.start()) != nil
    }

    func play(_ cue: Cue, on: Bool) {
        guard on, prepare(), engine.isRunning else { return }
        let buffer: AVAudioPCMBuffer
        if let b = buffers[cue] {
            buffer = b
        } else {
            guard let b = make(cue) else { return }
            buffers[cue] = b
            buffer = b
        }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.volume = volume(cue)
        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    private struct Tone {
        var freq: Double
        var amp: Double
        var decay: Double
        var delay: Double = 0
        var glide: Double? = nil
    }

    private func make(_ cue: Cue) -> AVAudioPCMBuffer? {
        switch cue {
        case .tick:
            // 雪を踏むサク
            return render(0.06, noise: 0.16, noiseDecay: 90, tones: [Tone(freq: 900, amp: 0.05, decay: 80)])
        case .tap:
            return render(0.08, noise: 0.05, noiseDecay: 120, tones: [Tone(freq: 660, amp: 0.2, decay: 60, glide: 820)])
        case .engine:
            // ディーゼルのブルン
            return render(0.9, noise: 0.18, noiseDecay: 4, tones: [Tone(freq: 55, amp: 0.4, decay: 3, glide: 80), Tone(freq: 110, amp: 0.15, decay: 3, glide: 160)])
        case .refuel:
            return render(0.5, noise: 0.05, noiseDecay: 30, tones: [Tone(freq: 784, amp: 0.2, decay: 8), Tone(freq: 1175, amp: 0.2, decay: 8, delay: 0.1)])
        case .siren:
            // 遠くの救急車（ピーポー）
            return render(1.2, noise: 0, tones: [Tone(freq: 960, amp: 0.16, decay: 1.2), Tone(freq: 770, amp: 0.16, decay: 1.2, delay: 0.4), Tone(freq: 960, amp: 0.12, decay: 1.5, delay: 0.8)])
        case .stuck:
            return render(0.5, noise: 0.08, noiseDecay: 30, tones: [Tone(freq: 196, amp: 0.25, decay: 5, glide: 150), Tone(freq: 207, amp: 0.15, decay: 5, glide: 160)])
        case .dawn:
            // 朝の鐘
            return render(1.8, noise: 0, tones: [Tone(freq: 523, amp: 0.25, decay: 1.6), Tone(freq: 1046, amp: 0.1, decay: 2.4), Tone(freq: 1568, amp: 0.05, decay: 3)])
        case .good:
            let notes = [659.0, 784.0, 1046.0]
            return render(1.0, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.2, decay: 4, delay: Double(i) * 0.1) })
        case .perfect:
            let notes = [784.0, 988.0, 1175.0, 1568.0, 1319.0, 1568.0]
            return render(1.6, noise: 0, tones: notes.enumerated().map { i, f in Tone(freq: f, amp: 0.18, decay: 3.5, delay: Double(i) * 0.1) })
        }
    }

    private func render(_ seconds: Double, noise: Double, noiseDecay: Double = 60, tones: [Tone]) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let frames = AVAudioFrameCount(seconds * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var rng = SeededRandom(seed: 27)
        var phases = Array(repeating: 0.0, count: tones.count)
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            var v = 0.0
            for (k, p) in tones.enumerated() where t >= p.delay {
                let local = t - p.delay
                var f = p.freq
                if let to = p.glide {
                    let x = min(1, local / max(0.01, seconds - p.delay))
                    f = p.freq + (to - p.freq) * x
                }
                phases[k] += 2 * .pi * f / rate
                let attack = min(1, local / 0.003)
                v += sin(phases[k]) * p.amp * exp(-local * p.decay) * attack
            }
            if noise > 0 {
                v += ((Double(rng.next() >> 11) / Double(1 << 53)) * 2 - 1) * noise * exp(-t * noiseDecay)
            }
            let tail = min(1, (seconds - t) / 0.01)
            data[i] = Float(max(-1, min(1, v * tail)))
        }
        return buffer
    }
}
