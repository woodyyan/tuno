import Foundation

public struct StageMeta: Sendable, Identifiable {
    public let id: StageID
    public let name: String
    public let short: String
    public let desc: String
}

/// 课程与出题。与网页版 src/lib/curriculum.ts 对应。
public enum Curriculum {
    public static let defaultRange = PitchRange(low: 48, high: 72)

    public static let stages: [StageMeta] = [
        StageMeta(id: .calibrate, name: "音域校准", short: "校准", desc: "唱一个舒服的长音，找到你的起音区"),
        StageMeta(id: .discriminate, name: "听辨训练", short: "听辨", desc: "两个音，听出哪个更高"),
        StageMeta(id: .longtone, name: "长音模唱", short: "长音", desc: "一个音，稳住不飘"),
        StageMeta(id: .interval, name: "音程跳进", short: "音程", desc: "两个音之间的跳跃"),
        StageMeta(id: .phrase, name: "旋律短句", short: "短句", desc: "唱熟悉的旋律"),
        StageMeta(id: .challenge, name: "完整乐句", short: "挑战", desc: "一整句，不看提示"),
    ]

    /// iOS 版首页练习路径：校准移到引导和设置里，路径只放 5 个训练阶段。
    public static let trainingStages: [StageID] = [.discriminate, .longtone, .interval, .phrase, .challenge]

    public static func meta(_ id: StageID) -> StageMeta { stages.first { $0.id == id } ?? stages[2] }
    public static func name(_ id: StageID) -> String { meta(id).name }

    public static func tolerance(for difficulty: Int) -> Int {
        Int(Stats.jsRound((62 - Double(difficulty - 1) * 3.8).clamped(25, 62)))
    }

    private static let naturalPC = [0, 2, 4, 5, 7, 9, 11]

    public static func snapToNatural(_ midi: Int) -> Int {
        let pc = Music.pitchClass(midi)
        var best = pc
        var diff = 99
        for n in naturalPC where abs(n - pc) < diff {
            diff = abs(n - pc)
            best = n
        }
        return midi + (best - pc)
    }

    public static func fitToRange(_ notes: [Note], _ range: PitchRange) -> [Note] {
        guard !notes.isEmpty else { return notes }
        let center = Double(range.low + range.high) / 2
        let avg = Stats.mean(notes.map { Double($0.midi) })
        var shift = Int(Stats.jsRound(center - avg))
        let lo = notes.map(\.midi).min()! + shift
        let hi = notes.map(\.midi).max()! + shift
        if hi > range.high + 2 {
            shift -= Int(ceil(Double(hi - range.high - 2) / 12)) * 12
        } else if lo < range.low - 2 {
            shift += Int(ceil(Double(range.low + 2 - lo) / 12)) * 12
        }
        return notes.map { Note(midi: $0.midi + shift, start: $0.start, dur: $0.dur) }
    }

    static func level(for difficulty: Int) -> Int {
        difficulty <= 3 ? 1 : difficulty <= 7 ? 2 : 3
    }

    static func randInt<R: RandomNumberGenerator>(_ lo: Int, _ hi: Int, _ rng: inout R) -> Int {
        hi <= lo ? lo : Int.random(in: lo...hi, using: &rng)
    }

    // MARK: 出题

    static func longTone<R: RandomNumberGenerator>(_ difficulty: Int, _ range: PitchRange, _ rng: inout R) -> Round {
        let span = Double(range.high - range.low)
        let edgeBias = (Double(difficulty - 1) / 9).clamped(0, 1) * 0.35
        let center = Double(range.low + range.high) / 2
        let offset = Double.random(in: -1..<1, using: &rng) * (span / 2) * (0.35 + edgeBias)
        let midi = snapToNatural(Int(Stats.jsRound((center + offset).clamped(Double(range.low), Double(range.high)))))
        let beats = difficulty >= 7 ? 4.0 : 3.0
        return Round(stage: .longtone, label: "长音 \(Music.noteLabel(midi))", hint: "把这个音稳住，别让它往下掉",
                     bpm: 60, notes: [Note(midi: midi, start: 0, dur: beats)])
    }

    static func interval<R: RandomNumberGenerator>(_ difficulty: Int, _ range: PitchRange, _ rng: inout R) -> Round {
        let pool = difficulty <= 3 ? [3, 4, 5] : difficulty <= 7 ? [4, 5, 7, 12] : [5, 7, 9, 12]
        let gap = pool.randomElement(using: &rng)!
        let down = difficulty >= 4 && Double.random(in: 0..<1, using: &rng) < 0.45
        var root = snapToNatural(randInt(range.low, range.high - 2, &rng))
        var second = down ? root - gap : root + gap
        if second < range.low - 3 || second > range.high + 3 {
            root = down ? range.low + gap : range.high - gap
            second = down ? root - gap : root + gap
        }
        return intervalRound(root: root, second: second, hintPrefix: nil)
    }

    static func intervalRound(root: Int, second: Int, hintPrefix: String?) -> Round {
        let up = second > root
        let dir = up ? "上行" : "下行"
        let name = Music.intervalName(second - root)
        return Round(
            stage: .interval,
            label: (hintPrefix ?? "") + "\(dir)\(name)",
            hint: "先听清楚，再跳到\(up ? "高" : "低")的那个音",
            bpm: 88,
            notes: [Note(midi: root, start: 0, dur: 1.2), Note(midi: second, start: 1.4, dur: 1.6)]
        )
    }

    static func phrase<R: RandomNumberGenerator>(_ difficulty: Int, _ range: PitchRange, count: Int, _ rng: inout R) -> Round {
        let lv = level(for: difficulty)
        let candidates = Songs.phrases.filter { $0.level == lv }
        let p = (candidates.isEmpty ? Songs.phrases : candidates).randomElement(using: &rng)!
        let take = count.clamped(3, p.notes.count)
        return Round(stage: .phrase, label: "\(p.name) · 前 \(take) 个音", hint: "用钢琴弹你熟悉的旋律，跟着唱",
                     bpm: p.bpm, notes: fitToRange(Array(p.notes.prefix(take)), range), phraseName: p.name)
    }

    /// 完整乐句默认速度：不再偷偷加速（旧版 bpm×1.12），默认 0.75× 慢练，
    /// 听的阶段可切 0.5× / 0.75× / 1×；难度来自曲目与容差，不来自速度。
    public static let challengeDefaultSpeed = 0.75
    /// 旋律类（短句 / 完整乐句）可选速度档位
    public static let speedOptions: [Double] = [0.5, 0.75, 1]

    static func challenge<R: RandomNumberGenerator>(_ difficulty: Int, _ range: PitchRange, _ rng: inout R) -> Round {
        let lv = level(for: difficulty)
        let candidates = Songs.phrases.filter { $0.level >= min(3, lv + 1) }
        let p = (candidates.isEmpty ? Songs.phrases : candidates).randomElement(using: &rng)!
        return Round(stage: .challenge, label: "\(p.name) · 完整乐句", hint: "整句一次唱完，中途不看提示",
                     bpm: p.bpm * challengeDefaultSpeed, notes: fitToRange(p.notes, range), phraseName: p.name,
                     speed: challengeDefaultSpeed)
    }

    static func discriminate<R: RandomNumberGenerator>(_ difficulty: Int, _ range: PitchRange, _ rng: inout R) -> Round {
        let pool = difficulty <= 3 ? [4, 5, 7] : difficulty <= 7 ? [2, 3, 4] : [1, 2]
        let gap = pool.randomElement(using: &rng)!
        let down = Double.random(in: 0..<1, using: &rng) < 0.5
        let root = randInt(range.low + 1, range.high - gap - 1, &rng)
        let second = down ? root - gap : root + gap
        return Round(stage: .discriminate, label: "哪个音更高", hint: "只听不唱：判断第二个音比第一个高还是低",
                     bpm: 90, notes: [Note(midi: root, start: 0, dur: 1), Note(midi: second, start: 1.4, dur: 1)])
    }

    public static func generateRound<R: RandomNumberGenerator>(_ stage: StageID, difficulty: Int, range: PitchRange, using rng: inout R) -> Round {
        switch stage {
        case .longtone, .calibrate: return longTone(difficulty, range, &rng)
        case .interval: return interval(difficulty, range, &rng)
        case .phrase: return phrase(difficulty, range, count: 3 + difficulty / 2, &rng)
        case .challenge: return challenge(difficulty, range, &rng)
        case .discriminate: return discriminate(difficulty, range, &rng)
        }
    }

    public static func generateRound(_ stage: StageID, difficulty: Int, range: PitchRange) -> Round {
        var g = SystemRandomNumberGenerator()
        return generateRound(stage, difficulty: difficulty, range: range, using: &g)
    }

    /// 薄弱音程专项加练（iOS 新增）：只出指定的音程与方向。
    public static func intervalDrill<R: RandomNumberGenerator>(semitones: Int, direction: Int, range: PitchRange, using rng: inout R) -> Round {
        let gap = max(1, abs(semitones))
        let root: Int
        if direction >= 0 {
            root = randInt(range.low, max(range.low, range.high - gap), &rng)
        } else {
            root = randInt(min(range.high, range.low + gap), range.high, &rng)
        }
        let second = direction >= 0 ? root + gap : root - gap
        var r = intervalRound(root: root, second: second, hintPrefix: "加练 · ")
        r.hint = "专项加练：这个音程你常跑，慢一点，先在心里唱准"
        return r
    }

    public static func intervalDrill(semitones: Int, direction: Int, range: PitchRange) -> Round {
        var g = SystemRandomNumberGenerator()
        return intervalDrill(semitones: semitones, direction: direction, range: range, using: &g)
    }
}

/// 音域校准：3 秒内采到的音高取中位数，练习音域 = 中位数 ±8 个半音。
public enum CalibrationMath {
    public static func median(_ midis: [Double]) -> Int? {
        guard midis.count >= 5 else { return nil }
        let sorted = midis.sorted()
        return Int(Stats.jsRound(sorted[sorted.count / 2]))
    }

    public static func range(around median: Int) -> PitchRange {
        PitchRange(low: (median - 8).clamped(36, 84), high: (median + 8).clamped(40, 88))
    }

    /// 麦克风检测频段：在练习音域外再放宽 3 个半音 ±6%（与网页版 tuneRange 一致）
    public static func detectionBand(for range: PitchRange) -> (min: Double, max: Double) {
        (Music.midiToFreq(range.low - 3) * 0.94, Music.midiToFreq(range.high + 3) * 1.06)
    }
}
