import SwiftUI
import TunoKit

/// 竖向音高泳道：中线 = 目标音，绿带 = 当前容差，点在上面就是唱高了。
/// 合并了网页版的横向标尺 PitchRuler 与音高轨迹 PitchTrail。
struct PitchLane: View {
    enum Mode: Equatable {
        /// 实时：最近 capacity 个点从右往左滚动，右侧是「现在」
        case live(capacity: Int, current: Double?)
        /// 回看：整段铺满
        case review
    }

    let points: [TrailSample]
    let tolerance: Int
    var mode: Mode = .review
    var range: Double = 100
    /// true = 显示音分；false = 显示「琴键」大白话
    var proUnits = false

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top: CGFloat = 24, bottom: CGFloat = 24
            let plotH = h - top - bottom
            func y(_ c: Double) -> CGFloat { top + plotH / 2 - CGFloat((c / range).clamped(-1, 1)) * plotH / 2 }

            // 容差带
            let tol = Double(tolerance)
            let band = CGRect(x: 0, y: y(tol), width: w, height: y(-tol) - y(tol))
            ctx.fill(Path(band), with: .color(Palette.goodSoft))
            for edge in [band.minY, band.maxY] {
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: edge)); $0.addLine(to: CGPoint(x: w, y: edge)) },
                           with: .color(Palette.goodFill), lineWidth: 1)
            }
            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(0))); $0.addLine(to: CGPoint(x: w, y: y(0))) },
                       with: .color(Palette.good.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
            for c in [range, -range] {
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(c))); $0.addLine(to: CGPoint(x: w, y: y(c))) },
                           with: .color(Palette.line2), lineWidth: 1)
            }

            // 轨迹：过渡段先画浅色细线，稳定段粗线盖在上面
            var nowX: CGFloat = w
            let built: (segments: [[TrailPoint]], transitionSegments: [[TrailPoint]], last: TrailPoint?)
            switch mode {
            case .live(let capacity, _):
                nowX = w * 0.8
                let step = Double(nowX) / Double(max(2, capacity) - 1)
                let count = points.count
                built = Trail.build(points, width: Double(nowX), height: Double(plotH), range: range,
                                    xOffset: Double(nowX) - Double(max(0, count - 1)) * step, step: step)
            case .review:
                built = Trail.build(points, width: Double(w - 24), height: Double(plotH), range: range, xOffset: 12)
            }
            for seg in built.transitionSegments {
                var p = Path()
                for (i, pt) in seg.enumerated() {
                    let q = CGPoint(x: pt.x, y: pt.y + Double(top))
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                ctx.stroke(p, with: .color(Palette.brand.opacity(0.35)),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            for seg in built.segments {
                var p = Path()
                for (i, pt) in seg.enumerated() {
                    let q = CGPoint(x: pt.x, y: pt.y + Double(top))
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                if seg.count == 1, let only = seg.first {
                    ctx.fill(Path(ellipseIn: CGRect(x: only.x - 2, y: only.y + Double(top) - 2, width: 4, height: 4)), with: .color(Palette.brand))
                } else {
                    ctx.stroke(p, with: .color(Palette.brand), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }

            if case .live(_, let current) = mode {
                // 左侧淡出
                ctx.fill(Path(CGRect(x: 0, y: 0, width: 36, height: h)),
                         with: .linearGradient(Gradient(colors: [Palette.lane, Palette.lane.opacity(0)]),
                                               startPoint: .zero, endPoint: CGPoint(x: 36, y: 0)))
                ctx.stroke(Path { $0.move(to: CGPoint(x: nowX, y: y(range))); $0.addLine(to: CGPoint(x: nowX, y: y(-range))) },
                           with: .color(Palette.brand.opacity(0.25)), lineWidth: 1.5)
                if let c = current {
                    let cy = y(c)
                    ctx.fill(Path(ellipseIn: CGRect(x: nowX - 14, y: cy - 14, width: 28, height: 28)), with: .color(Palette.brand.opacity(0.15)))
                    ctx.fill(Path(ellipseIn: CGRect(x: nowX - 7, y: cy - 7, width: 14, height: 14)), with: .color(Palette.brand))
                    ctx.stroke(Path(ellipseIn: CGRect(x: nowX - 7, y: cy - 7, width: 14, height: 14)), with: .color(Palette.card), lineWidth: 2.5)
                    let bubble = CGRect(x: nowX + 12, y: cy - 15, width: min(proUnits ? 58 : 64, w - nowX - 14), height: 30)
                    ctx.fill(Path(roundedRect: bubble, cornerRadius: 9), with: .color(Palette.ink))
                    ctx.draw(Text(proUnits ? Fmt.signedCents(c) : Keys.bubble(c)).font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.card),
                             at: CGPoint(x: bubble.midX, y: bubble.midY))
                }
            }

            // 刻度文字
            ctx.draw(Text(proUnits ? "偏高 +\(Int(range))¢" : "高 \(Keys.short(range)) 个键").font(.system(size: 11)).foregroundStyle(Palette.ink3),
                     at: CGPoint(x: 10, y: y(range) - 11), anchor: .leading)
            ctx.draw(Text(proUnits ? "偏低 −\(Int(range))¢" : "低 \(Keys.short(range)) 个键").font(.system(size: 11)).foregroundStyle(Palette.ink3),
                     at: CGPoint(x: 10, y: y(-range) + 11), anchor: .leading)
            ctx.draw(Text(proUnits ? "合格 ±\(tolerance)¢" : "合格区").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.good),
                     at: CGPoint(x: w - 10, y: y(tol) - 9), anchor: .trailing)
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.lane))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("音高泳道")
        .accessibilityValue(accessibilityText)
    }

    private var accessibilityText: String {
        if case .live(_, let current) = mode, let c = current {
            return proUnits ? "当前偏差 \(Fmt.signedCents(c))" : "当前 \(Keys.signed(c))"
        }
        return proUnits ? "合格范围正负 \(tolerance) 音分" : "中间绿色是合格区"
    }
}