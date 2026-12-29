import Charts
import SwiftUI
import TunoKit

/// Tab 2：进步。音准分 / 平均偏差（含周环比）/ 连续天数 / 14 天趋势 / 偏差分布 / 薄弱点加练 / 最近练习。
struct ProgressScreen: View {
    @Environment(AppModel.self) private var model
    @State private var width: CGFloat = 390
    @State private var showShare = false

    private var wide: Bool { width >= Layout.wide }
    /// 唱的记录（听辨没有音分偏差，不计入偏差统计）
    private var sung: [SessionRecord] { model.progress.history.filter { $0.stage != .discriminate } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 12) { statsRow; trendCard }.frame(maxWidth: .infinity)
                        VStack(spacing: 12) { distributionCard; weakSpotCard; recentCard }.frame(maxWidth: .infinity)
                    }
                } else {
                    statsRow
                    trendCard
                    distributionCard
                    weakSpotCard
                    recentCard
                }
                Text("数据只存在这台手机 · 右上角可生成分享图片")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ink3)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: Layout.maxContent)
            .frame(maxWidth: .infinity)
        }
        .readWidth($width)
        .background(Palette.bg.ignoresSafeArea())
        .fullScreenCover(isPresented: $showShare) {
            ShareCardScreen(progress: model.progress, dailyGoal: model.dailyGoal).environment(model)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            Text("进步").font(.system(size: 34, weight: .bold))
            Spacer()
            Button {
                showShare = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Palette.brandInk)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("分享我的进步")
            .padding(.trailing, -8)
        }
        .padding(.top, 6)
    }

    // MARK: 指标

    private var statsRow: some View {
        let recent = sung.suffix(7)
        let avg: Double? = recent.isEmpty ? nil : Stats.mean(recent.map(\.meanAbsCents))
        let delta = model.progress.weeklyCentsImprovement()
        let score = model.progress.pitchScore
        let pro = model.proUnits
        return HStack(spacing: 8) {
            stat("音准分", score > 0 ? "\(score)" : "--", unit: nil, sub: Text("近 7 次平均").foregroundStyle(Palette.ink3))
            if pro {
                stat("平均偏差", avg.map { String(Int(Stats.jsRound($0))) } ?? "--", unit: "¢", sub: deltaText(delta, pro: true))
            } else {
                stat("平均差距", avg.map(Keys.short) ?? "--", unit: avg == nil ? nil : " 键", sub: deltaText(delta, pro: false))
            }
            stat("连续练习", "\(model.streak)", unit: " 天", sub: Text("每天 \(model.dailyGoal) 关").foregroundStyle(Palette.ink3))
        }
    }

    private func deltaText(_ d: Int?, pro: Bool) -> Text {
        guard let d, d != 0 else { return Text("越小越好").foregroundStyle(Palette.ink3) }
        if pro {
            return d > 0 ? Text("↓ 比上周少 \(d)¢").foregroundStyle(Palette.good) : Text("↑ 比上周多 \(-d)¢").foregroundStyle(Palette.ok)
        }
        return d > 0 ? Text("比上周更准").foregroundStyle(Palette.good) : Text("比上周飘了一点").foregroundStyle(Palette.ok)
    }

    private func stat(_ title: String, _ value: String, unit: String?, sub: Text) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 12)).foregroundStyle(Palette.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(value).font(.system(size: 26, weight: .bold))
                if let unit { Text(unit).font(.system(size: 14)).foregroundStyle(Palette.ink3) }
            }
            .monospacedDigit()
            sub.font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(16)
    }

    // MARK: 趋势

    private var trendCard: some View {
        let trend = TrendBuilder.build(model.progress.history)
        let title: String = switch trend.unit {
        case .day: "音准分 · 近 14 天"
        case .round: "音准分 · 最近 \(trend.points.count) 次"
        case .empty: "音准分趋势"
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 15, weight: .bold))
                Spacer()
                if !trend.points.isEmpty {
                    Text("最高 \(trend.best)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.brandInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.brandSoft))
                }
            }
            if trend.unit == .empty {
                Text("还没有数据，先去练一关。")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink3)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                TrendChart(trend: trend).frame(height: 150)
                if trend.unit == .round && trend.points.count > 1 {
                    Text("练满两天后，这里会自动切换成按天看的长期趋势。").font(.system(size: 11.5)).foregroundStyle(Palette.ink3)
                }
            }
        }
        .padding(14)
        .card()
    }

    // MARK: 偏差分布

    private var distributionCard: some View {
        let last = sung.suffix(30)
        let total = Double(max(1, last.count))
        let near = Double(last.filter { $0.meanAbsCents <= 20 }.count)
        let mid = Double(last.filter { $0.meanAbsCents > 20 && $0.meanAbsCents <= 50 }.count)
        let far = Double(last.filter { $0.meanAbsCents > 50 }.count)
        let parts: [(String, Double, Color)] = [("很准", near, Palette.goodFill), ("有点飘", mid, Palette.okFill), ("明显跑调", far, Palette.badFill)]
        return VStack(alignment: .leading, spacing: 9) {
            Text(last.isEmpty ? "偏差分布" : "偏差分布 · 近 \(last.count) 次").font(.system(size: 15, weight: .bold))
            if last.isEmpty {
                Text("唱过几关后，这里会显示很准 / 有点飘 / 明显跑调的比例。").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            } else {
                GeometryReader { g in
                    HStack(spacing: 0) {
                        ForEach(parts.indices, id: \.self) { i in
                            Rectangle().fill(parts[i].2).frame(width: g.size.width * parts[i].1 / total)
                        }
                    }
                }
                .frame(height: 12)
                .clipShape(Capsule())
                HStack {
                    ForEach(parts.indices, id: \.self) { i in
                        HStack(spacing: 5) {
                            Circle().fill(parts[i].2).frame(width: 8, height: 8)
                            Text("\(parts[i].0) \(Int(Stats.jsRound(parts[i].1 / total * 100)))%")
                        }
                        if i < parts.count - 1 { Spacer() }
                    }
                }
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Palette.ink2)
                Text(model.proUnits ? "100¢ = 1 个半音 = 钢琴上相邻两个键" : "很准：不到 ¼ 个键 · 有点飘：¼～半个键 · 明显跑调：超过半个键")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.ink3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 薄弱点

    private var weakSpotCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("薄弱点").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.brandInk)
                Text(model.progress.weakSpot?.describe(pro: model.proUnits) ?? "再练几次，这里会告诉你哪个音程最容易跑。")
                    .font(.system(size: model.progress.weakSpot == nil ? 13.5 : 14.5, weight: model.progress.weakSpot == nil ? .regular : .semibold))
                    .foregroundStyle(model.progress.weakSpot == nil ? Palette.ink2 : Palette.ink)
            }
            Spacer(minLength: 0)
            if let spot = model.progress.weakSpot {
                Button("加练") { model.startDrill(spot) }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.onBrand)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Palette.brand))
                    .buttonStyle(.plain)
            }
        }
        .padding(14)
        .card()
    }

    // MARK: 最近练习

    private var recentCard: some View {
        let recent = Array(model.progress.history.suffix(8).reversed())
        return VStack(alignment: .leading, spacing: 6) {
            Text("最近练习").font(.system(size: 15, weight: .bold)).padding(.horizontal, 4)
            if recent.isEmpty {
                Text("还没有练习记录。").font(.system(size: 13)).foregroundStyle(Palette.ink3).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading).card()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.offset) { i, r in
                        HStack(spacing: 10) {
                            Circle().fill(Palette.toneStrong(Scoring.verdict(for: r.score).tone)).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(DisplayLabel.record(r, pro: model.proUnits)).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                Text("\(Curriculum.name(r.stage)) · \(r.date.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "zh_CN"))))")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Palette.ink3)
                            }
                            Spacer()
                            Text("\(r.score)").font(.system(size: 15, weight: .bold)).monospacedDigit()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        if i < recent.count - 1 { Divider().padding(.leading, 32) }
                    }
                }
                .card()
            }
        }
    }
}

private struct TrendChart: View {
    let trend: Trend

    var body: some View {
        Chart {
            ForEach(Array(trend.points.enumerated()), id: \.offset) { _, p in
                AreaMark(x: .value("时间", p.pos), yStart: .value("基线", 20), yEnd: .value("音准分", p.value))
                    .foregroundStyle(LinearGradient(colors: [Palette.brand.opacity(0.22), Palette.brand.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("时间", p.pos), y: .value("音准分", p.value))
                    .foregroundStyle(Palette.brand)
                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                    .symbol {
                        Circle().fill(Palette.card).overlay(Circle().stroke(Palette.brand, lineWidth: 2)).frame(width: 7, height: 7)
                    }
            }
            RuleMark(y: .value("及格线", 70))
                .foregroundStyle(Palette.ink3.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: .top, alignment: .leading) {
                    Text("及格线 70").font(.system(size: 10)).foregroundStyle(Palette.ink3)
                }
        }
        .chartXScale(domain: -0.03...1.03)
        .chartYScale(domain: 20...100)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [0.0, 1.0]) { value in
                AxisValueLabel {
                    let isStart = (value.as(Double.self) ?? 0) < 0.5
                    Text(trend.unit == .day ? (isStart ? "14 天前" : "今天") : (isStart ? "最早" : "最近"))
                        .font(.system(size: 10))
                }
            }
        }
        .accessibilityLabel("音准分趋势，最高 \(trend.best) 分")
    }
}