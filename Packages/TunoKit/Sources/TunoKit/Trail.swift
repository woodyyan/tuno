import Foundation

public struct TrailPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double
}

/// 音高轨迹：音分序列 → 坐标，NaN 处断开（换音滑音不画尖刺）。与网页版 trail.ts 对应。
public enum Trail {
    /// - Parameter range: 画布上下边缘对应的音分（默认 ±100¢）
    public static func build(_ points: [Double], width: Double, height: Double, range: Double = 100, xOffset: Double = 0, step: Double? = nil)
        -> (segments: [[TrailPoint]], last: TrailPoint?) {
        let mid = height / 2
        let dx = step ?? (points.count > 1 ? width / Double(points.count - 1) : width)
        var segments: [[TrailPoint]] = []
        var cur: [TrailPoint] = []
        var last: TrailPoint?
        for (i, c) in points.enumerated() {
            guard c.isFinite else {
                if !cur.isEmpty { segments.append(cur) }
                cur = []
                continue
            }
            let y = (mid - (c / range) * mid).clamped(2, height - 2)
            let p = TrailPoint(x: xOffset + Double(i) * dx, y: y)
            cur.append(p)
            last = p
        }
        if !cur.isEmpty { segments.append(cur) }
        return (segments, last)
    }

    /// 结果页用：压缩到最多 maxPoints 个点；窗口里只要有断点就整段标记为断开。
    public static func downsample(_ trail: [Double], maxPoints: Int = 240) -> [Double] {
        guard trail.count > maxPoints else { return trail }
        let step = Int((Double(trail.count) / Double(maxPoints)).rounded(.up))
        var out: [Double] = []
        var i = 0
        while i < trail.count {
            let win = trail[i..<min(trail.count, i + step)]
            out.append(win.contains { !$0.isFinite } ? .nan : win.last!)
            i += step
        }
        return out
    }
}
