import Foundation

public struct TrailPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double
}

/// 轨迹上的一个采样点。
/// - solid：音符稳定段内的点，画粗实线；
/// - transition：起音 / 换音过渡段的点，画浅色细线连接，不再完全断开
///   （短音的轨迹以前整段消失，用户以为没被听见）；
/// - gap：没声音 / 不在任何音里，断开。
public struct TrailSample: Sendable, Equatable {
    public var cents: Double
    public var isTransition: Bool

    public init(cents: Double, isTransition: Bool = false) {
        self.cents = cents
        self.isTransition = isTransition
    }

    public static let gap = TrailSample(cents: .nan)
    public var isGap: Bool { !cents.isFinite }
}

/// 音高轨迹：音分序列 → 坐标。稳定段粗线、过渡段浅色细线、gap 处断开。
public enum Trail {
    /// - Parameter range: 画布上下边缘对应的音分（默认 ±100¢）
    public static func build(_ points: [TrailSample], width: Double, height: Double, range: Double = 100,
                             xOffset: Double = 0, step: Double? = nil)
        -> (segments: [[TrailPoint]], transitionSegments: [[TrailPoint]], last: TrailPoint?) {
        let mid = height / 2
        let dx = step ?? (points.count > 1 ? width / Double(points.count - 1) : width)
        func point(_ i: Int) -> TrailPoint {
            let c = points[i].cents
            let y = (mid - (c / range) * mid).clamped(2, height - 2)
            return TrailPoint(x: xOffset + Double(i) * dx, y: y)
        }

        var segments: [[TrailPoint]] = []
        var cur: [TrailPoint] = []
        var last: TrailPoint?
        for i in points.indices {
            let s = points[i]
            guard !s.isGap, !s.isTransition else {
                if !cur.isEmpty { segments.append(cur) }
                cur = []
                continue
            }
            let p = point(i)
            cur.append(p)
            last = p
        }
        if !cur.isEmpty { segments.append(cur) }

        // 过渡段：连续的 transition 点连成浅色细线，并接上前后相邻的稳定点，
        // 这样滑音是「连过去的」，而不是两段粗线中间悬空。
        var transitionSegments: [[TrailPoint]] = []
        var i = 0
        while i < points.count {
            guard !points[i].isGap, points[i].isTransition else { i += 1; continue }
            var j = i
            while j + 1 < points.count, !points[j + 1].isGap, points[j + 1].isTransition { j += 1 }
            var seg: [TrailPoint] = []
            if i > 0, !points[i - 1].isGap, !points[i - 1].isTransition { seg.append(point(i - 1)) }
            for k in i...j { seg.append(point(k)) }
            if j + 1 < points.count, !points[j + 1].isGap, !points[j + 1].isTransition {
                seg.append(point(j + 1))
            }
            if seg.count > 1 { transitionSegments.append(seg) }
            i = j + 1
        }
        return (segments, transitionSegments, last)
    }

    /// 结果页用：压缩到最多 maxPoints 个点。
    /// 窗口内优先保留稳定点，其次过渡点，全是 gap 才标记断开
    /// （旧版窗口里只要有断点就整段断开，短音轨迹在结果页也容易消失）。
    public static func downsample(_ trail: [TrailSample], maxPoints: Int = 240) -> [TrailSample] {
        guard trail.count > maxPoints else { return trail }
        let step = Int((Double(trail.count) / Double(maxPoints)).rounded(.up))
        var out: [TrailSample] = []
        var i = 0
        while i < trail.count {
            let win = trail[i..<min(trail.count, i + step)]
            if let solid = win.last(where: { !$0.isGap && !$0.isTransition }) {
                out.append(solid)
            } else if let trans = win.last(where: { !$0.isGap }) {
                out.append(trans)
            } else {
                out.append(.gap)
            }
            i += step
        }
        return out
    }
}
