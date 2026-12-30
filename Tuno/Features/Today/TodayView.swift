import SwiftUI
import TunoKit

/// Tab 1：今日。音准分 + 今日目标环 + 一键「继续」+ 5 阶练习路径。
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var width: CGFloat = 390
    @State private var showCalibration = false

    private var wide: Bool { width >= Layout.wide }

    var body: some View {
        ScrollView {
            Group {
                if wide {
                    VStack(spacing: 16) {
                        header
                        HStack(alignment: .top, spacing: 20) {
                            VStack(spacing: 14) {
                                scoreCard
                                continueCard
                                calibrationBanner
                            }
                            .frame(maxWidth: .infinity)
                            pathSection.frame(maxWidth: .infinity)
                        }
                    }
                } else {
                    VStack(spacing: 14) {
                        header
                        scoreCard
                        continueCard
                        calibrationBanner
                        pathSection
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: Layout.maxContent)
            .frame(maxWidth: .infinity)
        }
        .readWidth($width)
        .background(Palette.bg.ignoresSafeArea())
        .fullScreenCover(isPresented: $showCalibration) {
            CalibrationView(mode: .settings) { showCalibration = false }.environment(model)
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Date.now.formatted(.dateTime.month().day().weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink3)
                Text("今日").font(.system(size: 34, weight: .bold))
            }
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").font(.system(size: 14))
                Text("\(model.streak) 天").font(.system(size: 15, weight: .bold)).monospacedDigit()
            }
            .foregroundStyle(Palette.flame)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Palette.flameSoft))
            .padding(.bottom, 4)
            .accessibilityLabel("连续练习 \(model.streak) 天")
        }
        .padding(.top, 6)
    }

    private var scoreCard: some View {
        let score = model.progress.pitchScore
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("音准分 · 近 7 次").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                Text(score > 0 ? "\(score)" : "--")
                    .font(.system(size: 54, weight: .bold))
                    .monospacedDigit()
                Text(Feedback.homeLine(score: score))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(score == 0 ? Palette.ink3 : Palette.tone(Scoring.verdict(for: score).tone))
            }
            Spacer()
            GoalRing(done: model.todayCount, goal: model.dailyGoal).frame(width: 104, height: 104)
        }
        .padding(18)
        .card()
    }

    private var continueCard: some View {
        let stage = model.continueStage
        let index = (Curriculum.trainingStages.firstIndex(of: stage) ?? 0) + 1
        let goalDone = model.todayCount >= model.dailyGoal
        return Button {
            model.start(stage)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "play.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white)
                    .offset(x: 2)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(.white.opacity(0.18)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(goalDone ? "再练一关" : "继续") · \(Curriculum.name(stage))")
                        .font(.system(size: 18, weight: .bold))
                    Text(goalDone ? "今日目标已完成 · 难度 \(model.progress.difficulty)" : "第 \(index) 关 · 难度 \(model.progress.difficulty) · 约 1 分钟")
                        .font(.system(size: 13))
                        .opacity(0.85)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: 0x23272E))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.line2, lineWidth: 1))
                .shadow(color: Color(hex: 0x101318, opacity: 0.22), radius: 14, y: 8))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var calibrationBanner: some View {
        if model.progress.range == nil {
            Button {
                showCalibration = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "pianokeys").foregroundStyle(Palette.brandInk)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("先做 20 秒音域校准").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                        Text("现在用的是默认音域 \(Fmt.range(Curriculum.defaultRange))").font(.system(size: 12.5)).foregroundStyle(Palette.ink3)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink3)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.brandTint))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.brandLine))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 练习路径

    private var pathSection: some View {
        let stages = Curriculum.trainingStages
        let unlockedCount = stages.filter(model.isUnlocked).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("练习路径").font(.system(size: 20, weight: .bold))
                Spacer()
                Text("已解锁 \(unlockedCount) / \(stages.count)").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            }
            .padding(.horizontal, 2)
            .padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(Array(stages.enumerated()), id: \.element) { i, stage in
                    PathRow(index: i + 1, stage: stage, isLast: i == stages.count - 1)
                }
            }
            .padding(.vertical, 4)
            .card()
        }
    }
}

private struct PathRow: View {
    @Environment(AppModel.self) private var model
    let index: Int
    let stage: StageID
    let isLast: Bool

    /// 当前（推荐练）/ 已过关 / 已解锁未过关 / 锁定（有进度）/ 锁定（前一阶也没解锁）
    private enum RowState { case current, passed, open, progress(UnlockStatus), blocked(StageID) }

    private var state: RowState {
        if model.isUnlocked(stage) {
            if model.continueStage == stage { return .current }
            return model.progress.isPassed(stage) ? .passed : .open
        }
        let lock = model.progress.unlockStatus(for: stage)
        if let from = lock.from, model.isUnlocked(from) { return .progress(lock) }
        return .blocked(lock.from ?? .longtone)
    }

    var body: some View {
        let meta = Curriculum.meta(stage)
        let s = state
        Button {
            model.start(stage)
        } label: {
            HStack(spacing: 12) {
                node(s)
                VStack(alignment: .leading, spacing: 1) {
                    Text(meta.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(model.isUnlocked(stage) ? Palette.ink : Palette.ink2)
                    subtitle(s, meta: meta)
                }
                Spacer(minLength: 8)
                trailing(s)
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .frame(height: 62)
            .background {
                if case .current = s { Palette.brandSoft }
            }
            .overlay(alignment: .topLeading) {
                if !isLast {
                    Rectangle()
                        .fill(isPassed(s) ? Palette.brandLine : Palette.fill)
                        .frame(width: 2, height: 18)
                        .offset(x: 30, y: 49)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!model.isUnlocked(stage))
        .accessibilityValue(accessibilityState(s))
        .accessibilityHint(model.isUnlocked(stage) ? "开始练习" : "")
    }

    private func isPassed(_ s: RowState) -> Bool {
        if case .passed = s { return true }
        return false
    }

    private func accessibilityState(_ s: RowState) -> String {
        switch s {
        case .current: "当前推荐"
        case .passed: "已过关"
        case .open: "已解锁"
        case .progress, .blocked: "未解锁"
        }
    }

    @ViewBuilder private func node(_ s: RowState) -> some View {
        switch s {
        case .current:
            Text("\(index)")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.onBrand)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Palette.brand))
                .overlay(Circle().stroke(Palette.fill, lineWidth: 4).padding(-4))
        case .passed:
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.brandInk)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Palette.brandSoft))
        case .open:
            Text("\(index)")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.brandInk)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Palette.card))
                .overlay(Circle().stroke(Palette.brandLine, lineWidth: 1.5))
        case .progress, .blocked:
            Image(systemName: "lock.fill")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink3)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Palette.fill))
        }
    }

    @ViewBuilder private func subtitle(_ s: RowState, meta: StageMeta) -> some View {
        switch s {
        case .progress(let lock):
            Text("\(min(lock.count, PracticeProgress.unlockNeedCount))/\(PracticeProgress.unlockNeedCount) 次 · 均分 \(lock.avg.map(String.init) ?? "--")/\(PracticeProgress.unlockNeedAvg)")
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Palette.brandInk)
        case .blocked(let from):
            Text("先解锁「\(Curriculum.name(from))」").font(.system(size: 13)).foregroundStyle(Palette.ink3)
        default:
            Text(meta.desc).font(.system(size: 13)).foregroundStyle(Palette.ink3).lineLimit(1)
        }
    }

    @ViewBuilder private func trailing(_ s: RowState) -> some View {
        switch s {
        case .current:
            Text("当前")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.onBrand)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(Palette.brandInk))
        case .passed:
            if let avg = model.progress.recentAverage(of: stage) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(avg)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink2)
                    Text(" 分").font(.system(size: 12)).foregroundStyle(Palette.ink3)
                }
                .monospacedDigit()
            }
        case .open:
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.brandInk)
        case .progress(let lock):
            let c = min(1, Double(lock.count) / Double(PracticeProgress.unlockNeedCount))
            let a = lock.avg.map { min(1, Double($0) / Double(PracticeProgress.unlockNeedAvg)) } ?? 0
            ZStack {
                Circle().stroke(Palette.fill, lineWidth: 4)
                Circle().trim(from: 0, to: c * 0.6 + a * 0.4)
                    .stroke(Palette.brand2, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 26, height: 26)
        case .blocked:
            EmptyView()
        }
    }
}