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

/// 评分。与网页版 src/lib/scoring.ts 1:1 移植：
/// 单音得分 = 命中率 × 60 + 稳定性 × 20 + 起音准确度 × 20；
/// 起音对齐 0.05–0.8 s，起音宽限 0.1 s，偏离中位数 250¢ 以上视为误检。
public enum Scoring {
    static let missPenalty = 120.0
    static let attackGrace = 0.1
    static let latenessMin = 0.05
    static let latenessMax = 0.8

    /// 音符的稳定段：跳过起音滑音与收尾下滑。返回相对乐句起点的秒数区间。
    public static func stableWindow(_ note: Note, bpm: Double) -> (start: Double, end: Double) {
        let spb = 60 / bpm
        let s = note.start * spb
        let e = (note.start + note.dur) * spb
        let dur = max(0.12, e - s)
        let grace = min(attackGrace, dur * 0.3)
        let tail = min(0.06, dur * 0.2)
        let start = s + grace
        return (start, max(start, e - tail))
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
        let grace = min(attackGrace, durSec * 0.3)
        let from = note.start * spb + grace
        let rawTo = (note.start + note.dur) * spb + 0.22
        let to = max(from + 0.12, min(rawTo, nextStartSeconds - 0.05))
        let raw = frameCents(samples, midi: note.midi, from: from, to: to)
        let cents = robustFilter(raw)

        if raw.count < 3 || cents.count < 3 {
            return NoteResult(midi: note.midi, meanCents: 0, meanAbsCents: missPenalty, onsetCents: 0,
                              hitRate: 0, std: 0, frames: raw.count)
        }
        let tol = Double(tolerance)
        let hits = cents.filter { abs($0) <= tol }.count
        let onsetCount = max(2, min(6, Int(Stats.jsRound(Double(cents.count) * 0.3))))
        return NoteResult(
            midi: note.midi,
            meanCents: Stats.mean(cents),
            meanAbsCents: Stats.mean(cents.map(abs)),
            onsetCents: Stats.mean(Array(cents.prefix(onsetCount))),
            hitRate: Double(hits) / Double(cents.count),
            std: Stats.stdev(cents),
            frames: cents.count
        )
    }

    public static func scoreRound(stage: StageID, label: String, notes: [Note], samples: [Sample], bpm: Double, tolerance: Int) -> RoundResult {
        let spb = 60 / bpm
        let aligned = alignToFirstAudible(samples, expectedFirstStart: notes.first.map { $0.start * spb } ?? 0)
        let results = notes.enumerated().map { i, n in
            scoreNote(n, nextStartSeconds: i + 1 < notes.count ? notes[i + 1].start * spb : .infinity,
                      samples: aligned, bpm: bpm, tolerance: tolerance)
        }
        let perNote = results.map { r -> Double in
            if r.frames < 3 { return 0 }
            let stability = (1 - r.std / 45).clamped(0, 1)
            let onset = (1 - abs(r.onsetCents) / 80).clamped(0, 1)
            return r.hitRate * 60 + stability * 20 + onset * 20
        }
        let score = Int(Stats.jsRound(Stats.mean(perNote)))
        return RoundResult(
            stage: stage,
            label: label,
            score: score,
            meanAbsCents: Stats.jsRound(Stats.mean(results.map(\.meanAbsCents))),
            hitRate: Stats.mean(results.map(\.hitRate)),
            noteResults: results,
            intervals: intervals(notes: notes, results: results),
            heard: results.contains { $0.frames >= 3 },
            passed: score >= 70
        )
    }

    public static func intervals(notes: [Note], results: [NoteResult]) -> [IntervalStat] {
        var out: [IntervalStat] = []
        guard notes.count > 1 else { return out }
        for i in 1..<notes.count {
            let semis = notes[i].midi - notes[i - 1].midi
            if semis == 0 { continue }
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
