import Foundation

/// 把音分换成普通人看得懂的「琴键」：钢琴上相邻两个键（含黑键）= 100¢。
/// 只用于显示；存储、导出、评分仍然是音分。
public enum Keys {
    /// 小于这个值算「几乎没差」
    public static let nearZero = 13.0

    /// 偏差大小（不带方向）：「¼ 个键」「半个键」「¾ 个键」「1 个键」「1 个半键」…；几乎没差返回 nil
    public static func amount(_ cents: Double) -> String? {
        let a = abs(cents)
        if a < nearZero { return nil }
        if a < 38 { return "¼ 个键" }
        if a < 63 { return "半个键" }
        if a < 88 { return "¾ 个键" }
        let halves = Int(Stats.jsRound(a / 50))
        let whole = halves / 2
        return halves % 2 == 1 ? "\(whole) 个半键" : "\(whole) 个键"
    }

    /// 指标卡用的短数值（单位「键」另写）：≈0 / ¼ / ½ / ¾ / 1 / 1.5 …
    public static func short(_ cents: Double) -> String {
        let a = abs(cents)
        if a < nearZero { return "≈0" }
        if a < 38 { return "¼" }
        if a < 63 { return "½" }
        if a < 88 { return "¾" }
        let halves = Int(Stats.jsRound(a / 50))
        return halves % 2 == 0 ? "\(halves / 2)" : "\(halves / 2).5"
    }

    /// 「平均差约半个键」「平均几乎没差」
    public static func average(_ cents: Double) -> String {
        guard let amt = amount(cents) else { return "平均几乎没差" }
        return "平均差约" + spaced(amt)
    }

    /// 带方向：「准」「高一点」「低一点」「高半个键」「低 1 个键」
    public static func signed(_ cents: Double) -> String {
        let a = abs(cents)
        if a < nearZero { return "准" }
        let dir = cents > 0 ? "高" : "低"
        if a < 38 { return dir + "一点" }
        return dir + spaced(amount(a) ?? "")
    }

    /// 实时气泡：「准」「↑ 偏高」「↓ 偏低」
    public static func bubble(_ cents: Double) -> String {
        if abs(cents) < nearZero { return "准" }
        return cents > 0 ? "↑ 偏高" : "↓ 偏低"
    }

    /// 音程的大白话：「往上跳 7 个琴键」
    public static func interval(semitones: Int, direction: Int) -> String {
        "往\(direction >= 0 ? "上" : "下")跳 \(abs(semitones)) 个琴键"
    }

    /// 数字（含 ¼ ¾）前加空格，汉字前不加
    public static func spaced(_ s: String) -> String {
        s.first?.isNumber == true ? " " + s : s
    }
}

/// 关卡标题的显示版本：音程关默认用「往上跳 N 个琴键」，专业单位下用乐理音程名。
/// 存储里的 label 不变（与网页版兼容）。
public enum DisplayLabel {
    static let drillPrefix = "加练 · "

    public static func round(_ r: Round, pro: Bool) -> String {
        // 旋律慢速时标题带速度，如「生日快乐 · 完整乐句 · 0.75×」
        if r.speed < 0.999 { return r.label + " · \(Round.speedText(r.speed))" }
        guard !pro, r.stage == .interval, r.notes.count == 2 else { return r.label }
        let s = r.notes[1].midi - r.notes[0].midi
        return prefix(r.label) + Keys.interval(semitones: abs(s), direction: s >= 0 ? 1 : -1)
    }

    public static func record(_ r: SessionRecord, pro: Bool) -> String {
        guard !pro, r.stage == .interval, let iv = r.intervals, iv.count == 1 else { return r.label }
        return prefix(r.label) + Keys.interval(semitones: iv[0].semitones, direction: iv[0].direction)
    }

    private static func prefix(_ label: String) -> String {
        label.hasPrefix(drillPrefix) ? drillPrefix : ""
    }
}

extension WeakSpot {
    /// 专业单位：「下行纯四度容易唱低约 26¢」；默认：「往下跳 5 个琴键时容易唱低（约 ¼ 个键）」
    public func describe(pro: Bool) -> String {
        if pro { return text }
        let how = cents < 0 ? "唱低" : "唱高"
        let amt = Keys.amount(Double(cents)) ?? "¼ 个键"
        return "\(Keys.interval(semitones: semitones, direction: direction))时容易\(how)（约\(Keys.spaced(amt))）"
    }
}

extension PracticeProgress {
    /// 某阶段是否「过关」：与解锁标准一致（1× ≥ 4 次，且最近 3 次平均 ≥ 72 分；慢速不算）
    public func isPassed(_ stage: StageID) -> Bool {
        qualifyingRecords(of: stage).count >= Self.unlockNeedCount && (recentAverage(of: stage) ?? 0) >= Self.unlockNeedAvg
    }

    /// 首页「继续」推荐的关：路径上第一个已解锁、还没过关的阶段；全部过关则取最高的已解锁阶段。
    public var recommendedStage: StageID {
        let path = Curriculum.trainingStages
        if let s = path.first(where: { unlocked.contains($0) && !isPassed($0) }) { return s }
        return path.last(where: { unlocked.contains($0) }) ?? .discriminate
    }
}
