import Foundation

public struct UnlockStatus: Sendable, Equatable {
    public let target: StageID
    public let from: StageID?
    public let unlocked: Bool
    public let count: Int
    public let avg: Int?
    public let countDone: Bool
    public let avgDone: Bool
    public let remainCount: Int
    public let remainAvg: Int?
}

public struct UnlockHint: Sendable, Equatable {
    public let target: StageID
    public let text: String
    /// 0...100
    public let percent: Int
}

public struct WeakSpot: Sendable, Hashable {
    public let semitones: Int
    public let direction: Int
    public let cents: Int
    public var text: String {
        let dir = direction == 1 ? "上行" : "下行"
        let how = cents < 0 ? "唱低" : "唱高"
        return "\(dir)\(Music.intervalName(semitones))容易\(how)约 \(abs(cents))¢"
    }
}

/// 进度规则。与网页版 src/lib/storage.ts 对应。
extension PracticeProgress {
    public static let stageOrder: [StageID] = [.calibrate, .discriminate, .longtone, .interval, .phrase, .challenge]
    public static let unlockNeedCount = 4
    public static let unlockNeedAvg = 72
    public static let historyCap = 400
    public static let eventsCap = 800

    public static func next(after stage: StageID) -> StageID? {
        guard let i = stageOrder.firstIndex(of: stage), i + 1 < stageOrder.count else { return nil }
        return stageOrder[i + 1]
    }

    public static func previous(of stage: StageID) -> StageID? {
        guard let i = stageOrder.firstIndex(of: stage), i > 0 else { return nil }
        return stageOrder[i - 1]
    }

    public func records(of stage: StageID) -> [SessionRecord] { history.filter { $0.stage == stage } }

    /// 计入晋升的记录：只有 1×。慢速（0.5× / 0.75×）是练习，记成绩但不算晋升与解锁。
    public func qualifyingRecords(of stage: StageID) -> [SessionRecord] {
        records(of: stage).filter(\.countsForProgress)
    }

    /// 某阶段最近 3 次（1×）平均分；不足 3 次返回 nil
    public func recentAverage(of stage: StageID) -> Int? {
        let recent = qualifyingRecords(of: stage).suffix(3)
        guard recent.count == 3 else { return nil }
        return Int(Stats.jsRound(Stats.mean(recent.map { Double($0.score) })))
    }

    public func unlockStatus(for target: StageID) -> UnlockStatus {
        let from = Self.previous(of: target)
        let recs = from.map(qualifyingRecords(of:)) ?? []
        let recent = recs.suffix(3)
        let avg = recent.count == 3 ? Int(Stats.jsRound(Stats.mean(recent.map { Double($0.score) }))) : nil
        let countDone = recs.count >= Self.unlockNeedCount
        let avgDone = (avg ?? 0) >= Self.unlockNeedAvg && avg != nil
        return UnlockStatus(
            target: target, from: from, unlocked: unlocked.contains(target), count: recs.count, avg: avg,
            countDone: countDone, avgDone: avgDone,
            remainCount: max(0, Self.unlockNeedCount - recs.count),
            remainAvg: avg.map { max(0, Self.unlockNeedAvg - $0) }
        )
    }

    /// 练完 stage 之后，距离解锁下一阶的提示（已解锁则为 nil）
    public func unlockHint(after stage: StageID) -> UnlockHint? {
        guard let next = Self.next(after: stage) else { return nil }
        let lock = unlockStatus(for: next)
        guard !lock.unlocked else { return nil }
        var parts: [String] = []
        if lock.remainCount > 0 { parts.append("再练 \(lock.remainCount) 次") }
        if lock.avg == nil { parts.append("先唱满 3 次拿到成绩") }
        else if let r = lock.remainAvg, r > 0 { parts.append("近 3 次平均再提 \(r) 分") }
        let c = min(1, Double(lock.count) / Double(Self.unlockNeedCount))
        let a = lock.avg.map { min(1, Double($0) / Double(Self.unlockNeedAvg)) } ?? 0
        return UnlockHint(target: next,
                          text: parts.isEmpty ? "已经达标，下一关就会解锁" : parts.joined(separator: " · "),
                          percent: Int(Stats.jsRound((c * 0.6 + a * 0.4) * 100)))
    }

    /// 记录一次练习结果：自适应难度、连续天数、今日关数、解锁。
    public func applying(_ result: RoundResult, now: Date = Date(), calendar: Calendar = .current) -> (progress: PracticeProgress, newlyUnlocked: [StageID]) {
        var p = self
        let day = DayKey.string(now, calendar: calendar)
        let yesterday = DayKey.daysAgo(1, from: now, calendar: calendar)

        p.history.append(SessionRecord(
            ts: (now.timeIntervalSince1970 * 1000).rounded(),
            stage: result.stage,
            score: result.score,
            meanAbsCents: result.meanAbsCents,
            hitRate: (result.hitRate * 1000).rounded() / 1000,
            label: result.label,
            intervals: result.intervals,
            speed: result.countsForProgress ? nil : result.speed
        ))
        if p.history.count > Self.historyCap { p.history.removeFirst(p.history.count - Self.historyCap) }

        // 慢速练习不推动也不拉低难度：只有 1× 成绩进自适应难度
        if result.countsForProgress {
            if result.score >= 85 {
                p.hitStreak += 1
                p.missStreak = 0
            } else if result.score < 70 {
                p.missStreak += 1
                p.hitStreak = 0
            } else {
                p.hitStreak = 0
                p.missStreak = 0
            }
            if p.hitStreak >= 2 {
                p.difficulty = min(10, p.difficulty + 1)
                p.hitStreak = 0
            } else if p.missStreak >= 2 {
                p.difficulty = max(1, p.difficulty - 1)
                p.missStreak = 0
            }
        }

        if todayDay != day {
            p.streak = lastDay == yesterday ? streak + 1 : 1
            p.todayCount = 1
        } else {
            p.todayCount = todayCount + 1
        }
        p.lastDay = day
        p.todayDay = day

        // 解锁：本阶段 1× 累计 ≥ 4 次，且最近 3 次（1×）平均 ≥ 72 分；慢速不计数
        var set = Set(p.unlocked)
        let same = p.qualifyingRecords(of: result.stage)
        let recent = same.suffix(3)
        if same.count >= Self.unlockNeedCount, recent.count == 3,
           Stats.mean(recent.map { Double($0.score) }) >= Double(Self.unlockNeedAvg),
           let next = Self.next(after: result.stage) {
            set.insert(next)
        }
        let newly = Self.stageOrder.filter { set.contains($0) && !unlocked.contains($0) }
        p.unlocked = Self.stageOrder.filter { set.contains($0) }
        return (p, newly)
    }

    public mutating func track(_ type: String, _ payload: [String: JSONScalar] = [:], now: Date = Date()) {
        events.append(AnalyticsEvent(ts: (now.timeIntervalSince1970 * 1000).rounded(), type: type, payload: payload))
        if events.count > Self.eventsCap { events.removeFirst(events.count - Self.eventsCap) }
    }

    /// 音准分：最近 7 次平均
    public var pitchScore: Int {
        let recent = history.suffix(7)
        guard !recent.isEmpty else { return 0 }
        return Int(Stats.jsRound(Stats.mean(recent.map { Double($0.score) })))
    }

    /// 今天已练关数（跨天自动归零；网页版这里会显示昨天的数字）
    public func todayCount(now: Date = Date(), calendar: Calendar = .current) -> Int {
        todayDay == DayKey.string(now, calendar: calendar) ? todayCount : 0
    }

    /// 当前连续天数（断档后归零；网页版会一直显示旧值直到下次练习）
    public func currentStreak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let today = DayKey.string(now, calendar: calendar)
        let yesterday = DayKey.daysAgo(1, from: now, calendar: calendar)
        return lastDay == today || lastDay == yesterday ? streak : 0
    }

    /// 最容易跑的音程：同类 ≥ 3 次、平均偏差 ≥ 18¢ 才算
    public var weakSpot: WeakSpot? {
        let all = history.flatMap { $0.intervals ?? [] }
        guard all.count >= 6 else { return nil }
        var order: [String] = []
        var groups: [String: (cents: [Double], semitones: Int, dir: Int)] = [:]
        for iv in all {
            let key = "\(iv.direction)_\(iv.semitones)"
            if groups[key] == nil {
                order.append(key)
                groups[key] = ([], iv.semitones, iv.direction)
            }
            groups[key]!.cents.append(iv.meanCents)
        }
        var worst: (abs: Double, cents: Int, dir: Int, semitones: Int)?
        for key in order {
            let g = groups[key]!
            guard g.cents.count >= 3 else { continue }
            let m = Stats.mean(g.cents)
            if worst == nil || abs(m) > worst!.abs {
                worst = (abs(m), Int(Stats.jsRound(m)), g.dir, g.semitones)
            }
        }
        guard let w = worst, w.abs >= 18 else { return nil }
        return WeakSpot(semitones: w.semitones, direction: w.dir, cents: w.cents)
    }

    /// 近 7 天 vs 前 7 天的平均偏差（¢）。任一周没有数据返回 nil。正数 = 本周偏差更小（进步）。
    public func weeklyCentsImprovement(now: Date = Date()) -> Int? {
        let nowMs = now.timeIntervalSince1970 * 1000
        let week = 7 * 86_400_000.0
        let sung = history.filter { $0.stage != .discriminate }
        let this = sung.filter { $0.ts > nowMs - week }.map(\.meanAbsCents)
        let last = sung.filter { $0.ts <= nowMs - week && $0.ts > nowMs - 2 * week }.map(\.meanAbsCents)
        guard !this.isEmpty, !last.isEmpty else { return nil }
        return Int(Stats.jsRound(Stats.mean(last) - Stats.mean(this)))
    }
}
