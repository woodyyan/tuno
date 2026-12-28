import Foundation

/// 面向非乐理用户的人话解释。
public enum Feedback {
    /// 平均偏差的解释（沿用网页版 centsMeaning）
    public static func centsMeaning(_ cents: Double) -> (label: String, hint: String) {
        let semis = abs(cents) / 100
        if semis < 0.2 { return ("几乎听不出来", "已经接近专业歌手的精度") }
        if semis < 0.5 { return ("轻微偏了一点点", "仔细听能听出来，日常唱歌已经算准") }
        let s = String(format: "%.1f", semis)
        if semis < 1 { return ("差了大约 \(s) 个半音", "1 个半音 = 钢琴上相邻两个键的距离") }
        return ("差了大约 \(s) 个半音", "相当于钢琴上 \(Int(Stats.jsRound(semis))) 个键的距离，明显跑调")
    }

    /// 演唱时的一句话实时反馈
    public static func live(_ cents: Double, tolerance: Int) -> (text: String, tone: Tone) {
        let a = abs(cents)
        let up = cents > 0
        if a <= 8 { return ("很准 · 稳住", .good) }
        if a <= Double(tolerance) { return (up ? "很准 · 稍微偏高一点" : "很准 · 稍微偏低一点", .good) }
        if a <= 60 { return (up ? "有点飘 · 往下收一点" : "有点飘 · 往上提一点", .ok) }
        return (up ? "明显偏高 · 往下收" : "明显偏低 · 往上提", .bad)
    }

    /// 首页音准分下方的一句话
    public static func homeLine(score: Int) -> String {
        if score == 0 { return "练完第一关就有分" }
        if score >= 85 { return "耳朵和嗓子对上了" }
        if score >= 70 { return "稳住了，继续保持" }
        return "再练几关会更稳"
    }

    public static func bandWord(_ t: Tone) -> String {
        switch t { case .good: "很准"; case .ok: "有点飘"; case .bad: "明显跑调" }
    }

    /// 「唱准的时间」下面的一句话
    public static func hitLine(_ rate: Double) -> String {
        if rate >= 0.85 { return "大部分时间都在合格区" }
        if rate >= 0.5 { return "一半以上时间唱准" }
        return "多数时间不在合格区"
    }

    /// 结果页得分下面的一句话：指出最该改的那个音，给出方向
    public static func resultTip(_ notes: [NoteResult], tolerance: Int, pro: Bool) -> String {
        guard !notes.isEmpty else { return "" }
        func who(_ i: Int) -> String {
            notes.count == 1 ? "这个音" : "第 \(i + 1) 个音 \(Music.noteName(notes[i].midi)) "
        }
        if let i = notes.firstIndex(where: { $0.frames < 3 }) {
            return "\(who(i))没唱出来，下次大胆开口"
        }
        let (i, worst) = notes.enumerated().max { abs($0.element.meanCents) < abs($1.element.meanCents) }!
        let c = worst.meanCents
        if abs(c) <= Double(tolerance) {
            return notes.count == 1 ? "一直在合格区里，保持这个感觉" : "每个音都在合格区里，保持这个感觉"
        }
        let amount = pro ? "\(Int(Stats.jsRound(abs(c))))¢" : Keys.spaced(Keys.amount(c) ?? "一点")
        return "\(who(i))唱\(c < 0 ? "低" : "高")了\(amount)，下次\(c < 0 ? "往上提一点" : "往下收一点")"
    }

    /// 唱准时间的颜色档
    public static func hitTone(_ rate: Double) -> Tone {
        rate >= 0.85 ? .good : rate >= 0.5 ? .ok : .bad
    }

    /// 偏差三档：很准 ≤20¢，有点飘 ≤50¢，明显跑调 >50¢
    public static func band(_ meanAbsCents: Double) -> Tone {
        if meanAbsCents <= 20 { return .good }
        if meanAbsCents <= 50 { return .ok }
        return .bad
    }
}
