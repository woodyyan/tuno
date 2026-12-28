import Foundation

public struct TrendPoint: Sendable, Equatable {
    /// 0...1，在横轴上的相对位置
    public let pos: Double
    public let value: Int
}

public struct Trend: Sendable, Equatable {
    public enum Unit: Sendable { case day, round, empty }
    public let unit: Unit
    public let points: [TrendPoint]
    public let best: Int
    public let dayCount: Int
}

/// 音准分趋势：优先按天（近 14 天）；不足 2 天时降级为按次（最近 14 次）。
public enum TrendBuilder {
    public static let daySpan = 14
    public static let maxRounds = 14

    public static func build(_ history: [SessionRecord], now: Date = Date(), calendar: Calendar = .current) -> Trend {
        guard !history.isEmpty else { return Trend(unit: .empty, points: [], best: 0, dayCount: 0) }

        let days = (0..<daySpan).map { DayKey.daysAgo(daySpan - 1 - $0, from: now, calendar: calendar) }
        var buckets: [String: [Double]] = [:]
        for h in history { buckets[DayKey.string(ms: h.ts, calendar: calendar), default: []].append(Double(h.score)) }

        var dayPoints: [TrendPoint] = []
        for (i, d) in days.enumerated() {
            guard let scores = buckets[d], !scores.isEmpty else { continue }
            dayPoints.append(TrendPoint(pos: Double(i) / Double(daySpan - 1), value: Int(Stats.jsRound(Stats.mean(scores)))))
        }
        if dayPoints.count >= 2 {
            return Trend(unit: .day, points: dayPoints, best: dayPoints.map(\.value).max() ?? 0, dayCount: dayPoints.count)
        }

        let rounds = Array(history.suffix(maxRounds))
        let n = Double(max(1, rounds.count - 1))
        let points = rounds.enumerated().map { i, r in
            TrendPoint(pos: rounds.count == 1 ? 0.5 : Double(i) / n, value: r.score)
        }
        return Trend(unit: .round, points: points, best: points.map(\.value).max() ?? 0, dayCount: dayPoints.count)
    }
}
