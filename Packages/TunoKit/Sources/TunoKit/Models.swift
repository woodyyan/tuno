import Foundation

/// 关卡 ID。原始值与网页版完全一致，导出的 JSON 两边通用。
public enum StageID: String, Codable, CaseIterable, Sendable, Hashable {
    case calibrate, discriminate, longtone, interval, phrase, challenge
}

public struct Note: Codable, Hashable, Sendable {
    public var midi: Int
    /// 起点（拍）
    public var start: Double
    /// 时值（拍）
    public var dur: Double

    public init(midi: Int, start: Double, dur: Double) {
        self.midi = midi
        self.start = start
        self.dur = dur
    }
}

public struct Phrase: Sendable {
    public let id: String
    public let name: String
    public let level: Int
    public let bpm: Double
    public let notes: [Note]
}

public struct Round: Sendable, Equatable {
    public var stage: StageID
    public var label: String
    public var hint: String
    /// 当前生效速度下的 bpm（听、唱、时间轴、评分都以它为准）
    public var bpm: Double
    public var notes: [Note]
    public var phraseName: String?
    /// 相对原速的倍率（0.5 / 0.75 / 1）。bpm 已经乘过它，改速度时用 baseBpm 重新缩放。
    public var speed: Double

    public init(stage: StageID, label: String, hint: String, bpm: Double, notes: [Note],
                phraseName: String? = nil, speed: Double = 1) {
        self.stage = stage
        self.label = label
        self.hint = hint
        self.bpm = bpm
        self.notes = notes
        self.phraseName = phraseName
        self.speed = speed
    }

    /// 原速 bpm（1× 时的 bpm）
    public var baseBpm: Double { speed > 0 ? bpm / speed : bpm }

    /// 慢速练习（<1×）只记成绩，不计难度晋升与解锁
    public var countsForProgress: Bool { speed >= 0.999 }

    /// 只缩放 bpm 一个点：播放、时间轴、评分、稳定段全部随之同步
    public mutating func setSpeed(_ newSpeed: Double) {
        guard newSpeed > 0 else { return }
        bpm = baseBpm * newSpeed
        speed = newSpeed
    }

    public static func speedText(_ speed: Double) -> String {
        if speed == speed.rounded() { return "\(Int(speed))×" }
        // 0.5 / 0.75 这类档位：去掉末尾多余的 0
        var s = String(format: "%.2f", speed)
        while s.hasSuffix("0") { s.removeLast() }
        return s + "×"
    }

    public var secondsPerBeat: Double { 60 / bpm }

    /// 整句时长（秒）
    public var seconds: Double {
        notes.map { ($0.start + $0.dur) * secondsPerBeat }.max() ?? 0
    }
}

public struct NoteResult: Codable, Sendable, Equatable {
    public var midi: Int
    public var meanCents: Double
    public var meanAbsCents: Double
    public var onsetCents: Double
    public var hitRate: Double
    public var std: Double
    public var frames: Int
    /// 真的没唱出（无有效帧，或长音有效帧不足）。短音只要有 1–2 帧就按已有帧打分，不算 missed。
    public var missed: Bool = false
    /// 在整句总分里的权重：短音降权，min(1, 时长秒 / 0.4)
    public var weight: Double = 1
}

public struct IntervalStat: Codable, Sendable, Hashable {
    public var semitones: Int
    /// 1 上行，-1 下行
    public var direction: Int
    public var meanCents: Double
}

public struct RoundResult: Sendable, Equatable {
    public var stage: StageID
    public var label: String
    public var score: Int
    public var meanAbsCents: Double
    public var hitRate: Double
    public var noteResults: [NoteResult]
    public var intervals: [IntervalStat]
    public var heard: Bool
    public var passed: Bool
    /// 本关速度倍率（默认 1）。<1 为慢速练习，不计难度晋升与解锁。
    public var speed: Double

    public init(stage: StageID, label: String, score: Int, meanAbsCents: Double, hitRate: Double,
                noteResults: [NoteResult], intervals: [IntervalStat], heard: Bool, passed: Bool,
                speed: Double = 1) {
        self.stage = stage
        self.label = label
        self.score = score
        self.meanAbsCents = meanAbsCents
        self.hitRate = hitRate
        self.noteResults = noteResults
        self.intervals = intervals
        self.heard = heard
        self.passed = passed
        self.speed = speed
    }

    public var countsForProgress: Bool { speed >= 0.999 }
}

public struct SessionRecord: Codable, Sendable, Equatable {
    /// 毫秒时间戳（与网页版 Date.now() 一致）
    public var ts: Double
    public var stage: StageID
    public var score: Int
    public var meanAbsCents: Double
    public var hitRate: Double
    public var label: String
    public var intervals: [IntervalStat]?
    /// 速度倍率；nil = 1×（旧记录与网页版记录都没有这个字段）。慢速记录 label 里也带「· 0.5×」。
    public var speed: Double?

    public init(ts: Double, stage: StageID, score: Int, meanAbsCents: Double, hitRate: Double, label: String,
                intervals: [IntervalStat]? = nil, speed: Double? = nil) {
        self.ts = ts
        self.stage = stage
        self.score = score
        self.meanAbsCents = meanAbsCents
        self.hitRate = hitRate
        self.label = label
        self.intervals = intervals
        self.speed = speed
    }

    /// 只有 1× 成绩计入难度晋升与解锁；慢速是练习
    public var countsForProgress: Bool { (speed ?? 1) >= 0.999 }

    enum CodingKeys: String, CodingKey { case ts, stage, score, meanAbsCents, hitRate, label, intervals, speed }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ts = try c.decode(Double.self, forKey: .ts)
        stage = try c.decode(StageID.self, forKey: .stage)
        score = Int(Stats.jsRound(try c.decode(Double.self, forKey: .score)))
        meanAbsCents = try c.decodeIfPresent(Double.self, forKey: .meanAbsCents) ?? 0
        hitRate = try c.decodeIfPresent(Double.self, forKey: .hitRate) ?? 0
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        intervals = try c.decodeIfPresent([IntervalStat].self, forKey: .intervals)
        speed = try c.decodeIfPresent(Double.self, forKey: .speed)
    }

    public var date: Date { Date(timeIntervalSince1970: ts / 1000) }
}

public enum JSONScalar: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let d = try? c.decode(Double.self) { self = .number(d) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        }
    }
}

public struct AnalyticsEvent: Codable, Sendable, Equatable {
    public var ts: Double
    public var type: String
    public var payload: [String: JSONScalar]
}

public struct PitchRange: Codable, Sendable, Equatable, Hashable {
    public var low: Int
    public var high: Int
    public init(low: Int, high: Int) {
        self.low = low
        self.high = high
    }
}

/// 全部练习进度。字段名与网页版 Progress 完全一致，导出 / 导入 JSON 两边兼容。
/// （不叫 Progress，避免与 Foundation.Progress 重名）
public struct PracticeProgress: Codable, Sendable, Equatable {
    public var version: Int
    public var stage: StageID
    public var difficulty: Int
    public var range: PitchRange?
    public var history: [SessionRecord]
    public var events: [AnalyticsEvent]
    public var hitStreak: Int
    public var missStreak: Int
    public var lastDay: String?
    public var streak: Int
    public var todayCount: Int
    public var todayDay: String?
    public var unlocked: [StageID]

    public static let initial = PracticeProgress(
        version: 1, stage: .discriminate, difficulty: 3, range: nil, history: [], events: [],
        hitStreak: 0, missStreak: 0, lastDay: nil, streak: 0, todayCount: 0, todayDay: nil,
        unlocked: [.calibrate, .discriminate, .longtone]
    )

    public init(version: Int, stage: StageID, difficulty: Int, range: PitchRange?, history: [SessionRecord],
                events: [AnalyticsEvent], hitStreak: Int, missStreak: Int, lastDay: String?, streak: Int,
                todayCount: Int, todayDay: String?, unlocked: [StageID]) {
        self.version = version
        self.stage = stage
        self.difficulty = difficulty
        self.range = range
        self.history = history
        self.events = events
        self.hitStreak = hitStreak
        self.missStreak = missStreak
        self.lastDay = lastDay
        self.streak = streak
        self.todayCount = todayCount
        self.todayDay = todayDay
        self.unlocked = unlocked
    }

    enum CodingKeys: String, CodingKey {
        case version, stage, difficulty, range, history, events, hitStreak, missStreak
        case lastDay, streak, todayCount, todayDay, unlocked
    }

    /// 缺字段一律回落到默认值（与网页版 loadProgress 的合并逻辑一致）。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PracticeProgress.initial
        func v<T: Decodable>(_ type: T.Type, _ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(type, forKey: key)) ?? nil
        }
        version = v(Int.self, .version) ?? d.version
        stage = v(StageID.self, .stage) ?? d.stage
        difficulty = v(Int.self, .difficulty) ?? d.difficulty
        range = v(PitchRange.self, .range)
        history = v([SessionRecord].self, .history) ?? d.history
        events = v([AnalyticsEvent].self, .events) ?? d.events
        hitStreak = v(Int.self, .hitStreak) ?? d.hitStreak
        missStreak = v(Int.self, .missStreak) ?? d.missStreak
        lastDay = v(String.self, .lastDay)
        streak = v(Int.self, .streak) ?? d.streak
        todayCount = v(Int.self, .todayCount) ?? d.todayCount
        todayDay = v(String.self, .todayDay)
        unlocked = v([StageID].self, .unlocked) ?? d.unlocked
    }
}
