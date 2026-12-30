import SwiftUI
import TunoKit

/// 进步页「分享数据报表」渲染成图片的内容。
/// 固定 375 pt 宽，不用 ScrollView / 交互控件（ImageRenderer 只能渲染静态内容）。
struct ShareCardView: View {
    let progress: PracticeProgress
    let now: Date
    /// 今日目标（关）
    var dailyGoal = 3

    private static let cardWidth: CGFloat = 375

    private var score: Int { progress.pitchScore }
    private var trend: Trend { TrendBuilder.build(progress.history, now: now) }
    private var sung: [SessionRecord] { progress.history.filter { $0.stage != .discriminate } }
    private var avgCents: Double? {
        let recent = sung.suffix(7)
        return recent.isEmpty ? nil : Stats.mean(recent.map(\.meanAbsCents))
    }
    private var todayCount: Int { progress.todayCount(now: now) }
    private var streak: Int { progress.currentStreak(now: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brandRow
            headline.padding(.top, 26)
            statsRow.padding(.top, 22)
            trendSection.padding(.top, 22)
            distribution.padding(.top, 22)
            Spacer(minLength: 0)
            footer
        }
        .padding(24)
        .frame(width: Self.cardWidth, alignment: .leading)
        .background(background)
    }

    // MARK: 背景

    private var background: some View {
        ZStack {
            Color.white
            LinearGradient(colors: [Palette.brand.opacity(0.16), Palette.brand.opacity(0.03), .clear],
                           startPoint: .topTrailing, endPoint: .center)
                .frame(height: 300)
                .frame(maxHeight: .infinity, alignment: .top)
            // 右下角淡淡的大号标识，当水印
            BrandMark(color: Palette.markInk.opacity(0.05), dot: Palette.markDot.opacity(0.14))
                .frame(width: 260, height: 260)
                .offset(x: 70, y: 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    private var brandRow: some View {
        HStack(spacing: 10) {
            AppIconTile(size: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text("音芽").font(.system(size: 18, weight: .bold))
                Text("NOOTIE").font(.system(size: 10, weight: .semibold)).tracking(2).foregroundStyle(Palette.brand)
            }
            Spacer()
            Text(Self.dateText(now))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.ink3)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.7)))
        }
    }

    // MARK: 结论

    private var headline: some View {
        let v = Scoring.verdict(for: score)
        let hasData = score > 0
        return VStack(alignment: .leading, spacing: 2) {
            Text("音准分 · 近 7 次平均").font(.system(size: 13)).foregroundStyle(Palette.ink2)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(hasData ? "\(score)" : "--")
                    .font(.system(size: 76, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                if hasData {
                    Text(Feedback.homeLine(score: score))   // 和首页同一句话
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Palette.tone(v.tone))
                }
            }
            Text(hasData ? "最近 \(min(7, progress.history.count)) 次练习 · 每天 5 分钟，把音准练回来" : "每天 5 分钟，把音准练回来")
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink3)
                .padding(.top, 4)
        }
    }

    // MARK: 指标

    private var statsRow: some View {
        HStack(spacing: 10) {
            statTile("平均差距", avgCents.map(Keys.short) ?? "--", unit: avgCents == nil ? nil : " 键",
                     note: avgCents.map { Keys.amount($0).map { "平均差" + Keys.spaced($0) } ?? "平均几乎没差" } ?? "练几关就有",
                     noteColor: avgCents.map { Palette.tone(Feedback.band($0)) } ?? Palette.ink3)
            statTile("连续练习", "\(streak)", unit: " 天",
                     note: streak > 0 ? "今天也要坚持" : "今天还没练",
                     noteColor: streak > 0 ? Palette.flame : Palette.ink3)
            statTile("今日目标", "\(min(todayCount, dailyGoal))/\(dailyGoal)", unit: nil,
                     note: todayCount >= dailyGoal ? "今日目标已完成" : "再练 \(dailyGoal - todayCount) 关",
                     noteColor: todayCount >= dailyGoal ? Palette.good : Palette.ink3)
        }
    }

    private func statTile(_ title: String, _ value: String, unit: String?, note: String, noteColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Palette.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value).font(.system(size: 22, weight: .bold)).foregroundStyle(Palette.ink)
                if let unit { Text(unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.ink3) }
            }
            .monospacedDigit()
            Text(note).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(noteColor).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }

    // MARK: 趋势（Canvas 手绘，不依赖 Swift Charts 在 ImageRenderer 里的行为）

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(trend.unit == .day ? "音准分 · 近 14 天" : trend.unit == .round ? "音准分 · 最近 \(trend.points.count) 次" : "音准分趋势")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                if !trend.points.isEmpty {
                    Text("最高 \(trend.best)").font(.system(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(Palette.brand)
                }
            }
            ShareTrendChart(trend: trend)
                .frame(height: 126)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }

    // MARK: 偏差分布

    @ViewBuilder private var distribution: some View {
        let last = Array(sung.suffix(30))
        if !last.isEmpty {
            let total = Double(last.count)
            let near = Double(last.filter { $0.meanAbsCents <= 20 }.count) / total
            let mid = Double(last.filter { $0.meanAbsCents > 20 && $0.meanAbsCents <= 50 }.count) / total
            let far = Double(last.filter { $0.meanAbsCents > 50 }.count) / total
            VStack(alignment: .leading, spacing: 8) {
                Text("偏差分布 · 近 \(last.count) 次").font(.system(size: 13, weight: .bold))
                GeometryReader { g in
                    HStack(spacing: 2) {
                        ForEach([(near, Palette.goodFill), (mid, Palette.okFill), (far, Palette.badFill)].indices, id: \.self) { i in
                            let part = [(near, Palette.goodFill), (mid, Palette.okFill), (far, Palette.badFill)][i]
                            if part.0 > 0 {
                                Capsule().fill(part.1).frame(width: max(4, g.size.width * part.0 - 2))
                            }
                        }
                    }
                }
                .frame(height: 10)
                HStack(spacing: 14) {
                    legend(Palette.goodFill, "很准", near)
                    legend(Palette.okFill, "有点飘", mid)
                    legend(Palette.badFill, "明显跑调", far)
                }
            }
        }
    }

    private func legend(_ color: Color, _ name: String, _ value: Double) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text("\(name) \(Int(Stats.jsRound(value * 100)))%").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.ink2)
        }
        .monospacedDigit()
    }

    // MARK: 底部

    private var footer: some View {
        HStack {
            Text("练于音芽 Nootie · 每天 5 分钟练音准")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.ink2)
            Spacer()
            BrandMark(color: Palette.markInk).frame(width: 16, height: 21)
        }
        .padding(.top, 26)
    }

    static func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: d)
    }
}

/// 分享卡里的趋势小图：渐变面积 + 折线 + 最高点 + 及格线
struct ShareTrendChart: View {
    let trend: Trend

    var body: some View {
        Canvas { ctx, size in
            if trend.unit == .empty {
                let text = Text("还没有练习记录").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                ctx.draw(text, at: CGPoint(x: size.width / 2, y: size.height / 2))
                return
            }
            let padL: CGFloat = 8, padR: CGFloat = 8, padT: CGFloat = 10, padB: CGFloat = 18
            let w = size.width - padL - padR
            let h = size.height - padT - padB
            let lo = 20.0, hi = 100.0
            func pt(_ p: TrendPoint) -> CGPoint {
                CGPoint(x: padL + CGFloat(p.pos) * w, y: padT + CGFloat((hi - Double(p.value)) / (hi - lo)) * h)
            }
            // 及格线
            let passY = padT + CGFloat((hi - 70) / (hi - lo)) * h
            ctx.stroke(Path { $0.move(to: CGPoint(x: padL, y: passY)); $0.addLine(to: CGPoint(x: padL + w, y: passY)) },
                       with: .color(Palette.ink3.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            ctx.draw(Text("及格线 70").font(.system(size: 9)).foregroundStyle(Palette.ink3),
                     at: CGPoint(x: padL, y: passY - 8), anchor: .leading)

            let pts = trend.points.map(pt)
            if pts.count >= 2 {
                var area = Path()
                area.move(to: CGPoint(x: pts[0].x, y: padT + h))
                for p in pts { area.addLine(to: p) }
                area.addLine(to: CGPoint(x: pts.last!.x, y: padT + h))
                area.closeSubpath()
                ctx.fill(area, with: .linearGradient(
                    Gradient(colors: [Palette.brand.opacity(0.24), Palette.brand.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: padT), endPoint: CGPoint(x: 0, y: padT + h)))

                var line = Path()
                line.move(to: pts[0])
                for p in pts.dropFirst() { line.addLine(to: p) }
                ctx.stroke(line, with: .color(Palette.brand), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
            for (i, p) in pts.enumerated() {
                let isLast = i == pts.count - 1
                let r: CGFloat = isLast ? 5 : 3
                let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(dot, with: .color(isLast ? Palette.brand : .white))
                ctx.stroke(dot, with: .color(Palette.brand), lineWidth: 2)
            }
            if let best = trend.points.max(by: { $0.value < $1.value }) {
                let p = pt(best)
                ctx.draw(Text("\(best.value)").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.brand),
                         at: CGPoint(x: p.x.clamped(padT + 12, size.width - 14), y: p.y - 14), anchor: .center)
            }
            let leftLabel = trend.unit == .day ? "14 天前" : "最早"
            let rightLabel = trend.unit == .day ? "今天" : "最近"
            ctx.draw(Text(leftLabel).font(.system(size: 10)).foregroundStyle(Palette.ink3),
                     at: CGPoint(x: padL, y: size.height - 6), anchor: .leading)
            ctx.draw(Text(rightLabel).font(.system(size: 10)).foregroundStyle(Palette.ink3),
                     at: CGPoint(x: padL + w, y: size.height - 6), anchor: .trailing)
        }
    }
}
