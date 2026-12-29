import Foundation

public struct Sample: Sendable, Equatable {
    /// 相对乐句起点的秒数
    public var t: Double
    public var freq: Double?
    public var rms: Double

    public init(t: Double, freq: Double?, rms: Double) {
        self.t = t
        self.freq = freq
        self.rms = rms
    }
}

public enum Tone: Sendable { case good, ok, bad }

public struct Verdict: Sendable, Equatable {
    public let text: String
    public let tone: Tone
}

/// 评分。原与网页版 src/lib/scoring.ts 1:1 移植，2026-12-29 起短音宽容（快速档）：
/// 单音得分 = 命中率 × 60 + 稳定性 × 20 + 起音准确度 × 20；
/// 起音对齐 0.05–0.8 s，起音宽限 0.1 s，偏离中位数 250¢ 以上视为误检。
/// 短音（时长 <0.35 s）：起音宽限与收尾裁剪按比例收小（稳定段更长、轨迹不断），
/// 有效帧 1–2 帧也按已有帧打分不判 0，总分权重 = min(1, 时长 / 0.4)。
/// 长音（≥0.5 s）宽限与权重与旧版完全一致，单音 / 音程阶段无回归。
public enum Scoring {
    static let missPenalty = 120.0
    static let attackGrace = 0.1
    static let latenessMin = 0.05
    static let latenessMax = 0.8
    /// 短于这个时长（秒）算短音：帧数不足不判 0
    static let shortNoteSec = 0.35

    /// 起音宽限：长音封顶 0.1 s，短音按时长 20% 收小，把更多帧留给稳定段
    static func grace(durSec: Double) -> Double { min(attackGrace, durSec * 0.2) }
    /// 收尾裁剪：长音封顶 0.06 s，短音按时长 15% 收小
    static func tail(durSec: Double) -> Double { min(0.06, durSec * 0.15) }
    /// 总分权重：短音降权，长音为 1
    static func weight(durSec: Double) -> Double { min(1, durSec / 0.4) }

    /// 音符的稳定段：跳过起音滑音与收尾下滑。返回相对乐句起点的秒数区间。
    public static func stableWindow(_ note: Note, bpm: Double) -> (start: Double, end: Double) {
        let spb = 60 / bpm
        let s = note.start * spb
        let e = (note.start + note.dur) * spb
        let dur = max(0.12, e - s)
        let start = s + grace(durSec: dur)
        return (start, max(start, e - tail(durSec: dur)))
    }

    static func alignToFirstAudible(_ samples: [Sample], expectedFirstStart: Double) -> [Sample] {
        guard let first = samples.first(where: { $0.freq != nil && $0.rms >= 0.006 }) else { return samples }
        let lateness = first.t - expectedFirstStart
        if lateness <= latenessMin || lateness >= latenessMax { return samples }
        return samples.map { Sample(t: $0.t - lateness, freq: $0.freq, rms: $0.rms) }
    }

    static func frameCents(_ samples: [Sample], midi: Int, from: Double, to: Double) -> [Double] {
        var out: [Double] = []
        for s in samples where s.t >= from && s.t <= to {
            guard let f = s.freq else { continue }
            let c = Music.cents(f, target: midi)
            if abs(c) > 600 { continue }
            out.append(c)
        }
        return out
    }

    static func robustFilter(_ cents: [Double]) -> [Double] {
        guard cents.count >= 4 else { return cents }
        let sorted = cents.sorted()
        let med = sorted[sorted.count / 2]
        return cents.filter { abs($0 - med) <= 250 }
    }

    public static func scoreNote(_ note: Note, nextStartSeconds: Double, samples: [Sample], bpm: Double, tolerance: Int) -> NoteResult {
        let spb = 60 / bpm
        let durSec = note.dur * spb
        let from = note.start * spb + grace(durSec: durSec)
        let rawTo = (note.start + note.dur) * spb + 0.22
        let to = max(from + 0.12, min(rawTo, nextStartSeconds - 0.05))
        let raw = frameCents(samples, midi: note.midi, from: from, to: to)
        let cents = robustFilter(raw)
        let w = weight(durSec: durSec)

        // 短音天然只有几帧：只要唱到了（≥1 帧）就按已有帧打分，不整音判 0；
        // 长音仍要求 ≥3 帧，免得一声咳嗽也算唱过。完全没帧才是 missed。
        let minFrames = durSec < shortNoteSec ? 1 : 3
        if cents.count < minFrames {
            return NoteResult(midi: note.midi, meanCents: 0, meanAbsCents: missPenalty, onsetCents: 0,
                              hitRate: 0, std: 0, frames: raw.count, missed: true, weight: w)
        }
        let tol = Double(tolerance)
        let hits = cents.filter { abs($0) <= tol }.count
        let onsetCount = max(1, min(6, Int(Stats.jsRound(Double(cents.count) * 0.3))))
        return NoteResult(
            midi: note.midi,
            meanCents: Stats.mean(cents),
            meanAbsCents: Stats.mean(cents.map(abs)),
            onsetCents: Stats.mean(Array(cents.prefix(onsetCount))),
            hitRate: Double(hits) / Double(cents.count),
            std: Stats.stdev(cents),
            frames: cents.count,
            missed: false,
            weight: w
        )
    }

    public static func scoreRound(stage: StageID, label: String, notes: [Note], samples: [Sample], bpm: Double,
                                  tolerance: Int, speed: Double = 1) -> RoundResult {
        let spb = 60 / bpm
        let aligned = alignToFirstAudible(samples, expectedFirstStart: notes.first.map { $0.start * spb } ?? 0)
        let results = notes.enumerated().map { i, n in
            scoreNote(n, nextStartSeconds: i + 1 < notes.count ? notes[i + 1].start * spb : .infinity,
                      samples: aligned, bpm: bpm, tolerance: tolerance)
        }
        // 短音降权汇总：一个 0.25 s 的八分音符不该和长音同等拉低总分
        func weightedMean(_ values: [Double]) -> Double {
            let totalWeight = results.map(\.weight).reduce(0, +)
            guard totalWeight > 0 else { return Stats.mean(values) }
            return zip(values, results).map { $0 * $1.weight }.reduce(0, +) / totalWeight
        }
        let perNote = results.map { r -> Double in
            if r.missed { return 0 }
            let stability = (1 - r.std / 45).clamped(0, 1)
            let onset = (1 - abs(r.onsetCents) / 80).clamped(0, 1)
            return r.hitRate * 60 + stability * 20 + onset * 20
        }
        let score = Int(Stats.jsRound(weightedMean(perNote)))
        // 慢速成绩在记录里标明速度，如「生日快乐 · 完整乐句 · 0.5×」
        let suffix = " · \(Round.speedText(speed))"
        let finalLabel = speed < 0.999 && !label.hasSuffix(suffix) ? label + suffix : label
        return RoundResult(
            stage: stage,
            label: finalLabel,
            score: score,
            meanAbsCents: Stats.jsRound(weightedMean(results.map(\.meanAbsCents))),
            hitRate: weightedMean(results.map(\.hitRate)),
            noteResults: results,
            intervals: intervals(notes: notes, results: results),
            heard: results.contains { !$0.missed },
            passed: score >= 70,
            speed: speed
        )
    }

    public static func intervals(notes: [Note], results: [NoteResult]) -> [IntervalStat] {
        var out: [IntervalStat] = []
        guard notes.count > 1 else { return out }
        for i in 1..<notes.count {
            let semis = notes[i].midi - notes[i - 1].midi
            if semis == 0 { continue }
            // 没唱出的音 meanCents 是占位 0，记进去会污染薄弱音程统计
            if results[i].missed || results[i - 1].missed { continue }
            out.append(IntervalStat(semitones: abs(semis), direction: semis > 0 ? 1 : -1,
                                    meanCents: Stats.jsRound(results[i].meanCents)))
        }
        return out
    }

    public static func verdict(for score: Int) -> Verdict {
        if score >= 85 { return Verdict(text: "太准了", tone: .good) }
        if score >= 70 { return Verdict(text: "唱对了，再稳一点", tone: .ok) }
        return Verdict(text: "再来一次，慢一点", tone: .bad)
    }
}
