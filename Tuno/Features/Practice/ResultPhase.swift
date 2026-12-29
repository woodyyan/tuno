import SwiftUI
import TunoKit

/// 4. 看结果。信息按「结论 → 哪里偏 → 怎么偏 → 进度」从上往下排：
/// 得分 + 一句话建议 / 每个音的偏差 / 音高轨迹（含唱准时间）/ 解锁进度。
/// 回放对比、再唱一次放进底部操作栏，和「下一题」并列。
struct ResultPhase: View {
    let session: PracticeSession
    let wide: Bool
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @State private var showAllNotes = false

    /// 音符多于这个数时先折叠（完整乐句最多 14 个音）
    private static let foldLimit = 6

    var body: some View {
        ScrollView {
            Group {
                if let r = session.result, r.heard {
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            VStack(spacing: 20) { scoreHeader(r); perNote(r) }.frame(maxWidth: .infinity)
                            VStack(spacing: 20) { trailCard(r); unlockCard }.frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 20) {
                            scoreHeader(r)
                            perNote(r)
                            trailCard(r)
                            unlockCard
                        }
                    }
                } else {
                    notHeard
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: wide ? Layout.maxContent : Layout.maxColumn)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { actionBar }
    }

    // MARK: 结论

    private func scoreHeader(_ r: RoundResult) -> some View {
        let v = Scoring.verdict(for: r.score)
        return HStack(spacing: 16) {
            ScoreRing(score: r.score, tone: v.tone, size: 104)
            VStack(alignment: .leading, spacing: 6) {
                Text(v.text).font(.system(size: 26, weight: .bold)).foregroundStyle(Palette.tone(v.tone))
                Text(Feedback.resultTip(r.noteResults, tolerance: session.tolerance, pro: model.proUnits))
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if r.speed < 0.999 {
                    Text("\(Round.speedText(r.speed)) 慢速练习 · 不计难度晋升")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.ink3)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 每个音

    private func perNote(_ r: RoundResult) -> some View {
        let all = r.noteResults
        let folded = all.count > Self.foldLimit && !showAllNotes
        let shown = folded ? Array(all.prefix(Self.foldLimit - 1)) : all
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(all.count == 1 ? "这个音" : "每个音").font(.system(size: 15, weight: .bold))
                Spacer()
                Text("← 偏低 · 偏高 →").font(.system(size: 12)).foregroundStyle(Palette.ink3)
            }
            .padding(.bottom, 2)
            ForEach(Array(shown.enumerated()), id: \.offset) { _, n in
                NoteDeviationRow(result: n, tolerance: session.tolerance, proUnits: model.proUnits)
            }
            if all.count > Self.foldLimit {
                Button(showAllNotes ? "收起" : "显示全部 \(all.count) 个音") {
                    withAnimation(.easeInOut(duration: 0.2)) { showAllNotes.toggle() }
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.brandInk)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 音高轨迹（含唱准时间）

    private func trailCard(_ r: RoundResult) -> some View {
        let pct = Int(Stats.jsRound(r.hitRate * 100))
        let tone = Feedback.hitTone(r.hitRate)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("你的音高轨迹").font(.system(size: 15, weight: .bold))
                Spacer()
                Text("唱准").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                Text("\(pct)%").font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(Palette.tone(tone))
            }
            PitchLane(points: session.reviewTrail, tolerance: session.tolerance, mode: .review, proUnits: model.proUnits)
                .frame(height: 170)
            Text("唱准 = 落在中间绿色合格区里的时间")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink3)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 解锁进度

    @ViewBuilder private var unlockCard: some View {
        if let hint = session.unlockHint {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(Palette.ink3)
                    Text("距离解锁「\(Curriculum.name(hint.target))」").font(.system(size: 13)).foregroundStyle(Palette.ink2)
                    Spacer()
                    Text("\(hint.percent)%").font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(Palette.brandInk)
                }
                ProgressView(value: Double(hint.percent), total: 100).tint(Palette.brand)
                Text(hint.text).font(.system(size: 12)).foregroundStyle(Palette.ink3)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .inset(14)
        }
    }

    // MARK: 底部操作栏

    private var actionBar: some View {
        let heard = session.result?.heard == true
        return VStack(spacing: 10) {
            if heard {
                Button(session.drill == nil ? "下一题" : "再来一组") { session.next() }
                    .buttonStyle(PrimaryButtonStyle())
                HStack(spacing: 10) {
                    Button {
                        session.replay()
                    } label: {
                        Label(replayTitle, systemImage: session.isReplaying ? "speaker.wave.2.fill" : "play.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(session.isReplaying || !session.hasRecording)
                    .accessibilityHint("先放标准音，再放你的录音")
                    Button {
                        session.retry()
                    } label: {
                        Label("再唱一次", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            } else {
                Button("再唱一次") { session.retry() }.buttonStyle(PrimaryButtonStyle())
                Button("返回", action: close).buttonStyle(TextActionStyle(color: Palette.ink2))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: Layout.maxColumn)
        .frame(maxWidth: .infinity)
        .background(Palette.bg)
    }

    /// 回放对比：先放标准音，再放你的录音；按钮上显示正在放哪一段
    private var replayTitle: String {
        switch session.replayPart {
        case .reference: "标准音…"
        case .mine: "你的录音…"
        case nil: "回放对比"
        }
    }

    private var notHeard: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.slash").font(.system(size: 34)).foregroundStyle(Palette.brandInk)
                .frame(width: 76, height: 76).background(Circle().fill(Palette.brandSoft)).padding(.top, 40)
            Text("这次没听到你的声音").font(.system(size: 22, weight: .bold))
            Text("声音太小或离手机太远。靠近一点、戴上耳机，再唱一次。这次不计入成绩。")
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
        }
    }
}

struct NoteDeviationRow: View {
    let result: NoteResult
    let tolerance: Int
    var proUnits = false

    private var deviationText: String {
        if result.missed { return "没唱出" }
        return proUnits ? Fmt.signedCents(result.meanCents) : Keys.signed(result.meanCents)
    }

    var body: some View {
        let missed = result.missed
        let tone = Feedback.band(result.meanAbsCents)
        HStack(spacing: 10) {
            Text(Music.noteLabel(result.midi))
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .frame(width: 78, alignment: .leading)
            GeometryReader { g in
                let w = g.size.width, half = w / 2
                let tolW = half * CGFloat(Double(tolerance) / 100)
                let c = CGFloat((result.meanCents / 100).clamped(-1, 1))
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.bg)
                    Rectangle().fill(Palette.goodSoft).frame(width: tolW * 2).offset(x: half - tolW)
                    if !missed {
                        Capsule().fill(Palette.toneStrong(tone))
                            .frame(width: max(4, abs(c) * half), height: 8)
                            .offset(x: c >= 0 ? half : half + c * half)
                    }
                    Rectangle().fill(Palette.ink3.opacity(0.6)).frame(width: 1.5, height: 18).offset(x: half - 0.75)
                }
                .frame(height: 10)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 18)
            Text(deviationText)
                .font(.system(size: 14, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(missed ? Palette.ink3 : Palette.tone(tone))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: proUnits ? 56 : 80, alignment: .trailing)
        }
        .frame(height: 30)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Music.noteLabel(result.midi))，\(deviationText)")
    }
}