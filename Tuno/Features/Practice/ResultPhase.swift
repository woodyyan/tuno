import SwiftUI
import TunoKit

/// 4. 看结果：得分 + 人话解释 + 回放对比 + 每个音 + 音高轨迹 + 解锁进度
struct ResultPhase: View {
    let session: PracticeSession
    let wide: Bool
    let close: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            Group {
                if let r = session.result, r.heard {
                    if wide {
                        HStack(alignment: .top, spacing: 20) {
                            VStack(spacing: 14) { scoreHeader(r); stats(r); replayCard }.frame(maxWidth: .infinity)
                            VStack(spacing: 14) { perNote(r); trailCard; unlockCard }.frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 14) {
                            scoreHeader(r)
                            stats(r)
                            replayCard
                            perNote(r)
                            unlockCard
                            trailCard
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
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 2) {
                Button(session.drill == nil ? "下一题" : "再来一组") { session.next() }
                    .buttonStyle(PrimaryButtonStyle())
                Button("再唱一次") { session.retry() }
                    .buttonStyle(TextActionStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .frame(maxWidth: Layout.maxColumn)
            .frame(maxWidth: .infinity)
            .background(.white)
        }
    }

    private func scoreHeader(_ r: RoundResult) -> some View {
        let v = Scoring.verdict(for: r.score)
        return HStack(spacing: 18) {
            ScoreRing(score: r.score, tone: v.tone)
            VStack(alignment: .leading, spacing: 4) {
                Text(v.text).font(.system(size: 26, weight: .bold)).foregroundStyle(Palette.tone(v.tone))
                Text("命中 60% + 稳定 20%\n+ 起音 20%").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            }
            Spacer(minLength: 0)
        }
    }

    private func stats(_ r: RoundResult) -> some View {
        let band = Feedback.band(r.meanAbsCents)
        let hit = "\(Int(Stats.jsRound(r.hitRate * 100)))%"
        let meaning = Feedback.centsMeaning(r.meanAbsCents)
        return HStack(spacing: 10) {
            if model.proUnits {
                statTile("平均偏差", "\(Int(r.meanAbsCents))¢", meaning.label, Palette.tone(band))
                statTile("在合格范围内", hit, meaning.hint, Palette.ink2)
            } else {
                // 大字是分档词，小字用「琴键」说明差了多少
                statTile("平均差距", Feedback.bandWord(band), Keys.average(r.meanAbsCents), Palette.ink2, valueColor: Palette.tone(band))
                statTile("唱准的时间", hit, Feedback.hitLine(r.hitRate), Palette.ink2)
            }
        }
    }

    private func statTile(_ title: String, _ value: String, _ sub: String, _ subColor: Color, valueColor: Color = Palette.ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(Palette.ink3)
            Text(value).font(.system(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(valueColor)
            Text(sub).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(subColor).lineLimit(2)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inset(14)
    }

    private var replayCard: some View {
        Button {
            session.replay()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: session.isReplaying ? "speaker.wave.2.fill" : "play.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Palette.brand))
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.isReplaying ? "正在回放…" : "回放对比").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.ink)
                    HStack(spacing: 6) {
                        tag("标准音", Palette.brand, .white)
                        Text("→ 停 0.3 秒 →").font(.system(size: 12)).foregroundStyle(Palette.ink3)
                        tag("你的录音", Palette.accent, Palette.accentSoft)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.brandTint))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.brandLine))
        }
        .buttonStyle(.plain)
        .disabled(session.isReplaying || !session.hasRecording)
    }

    private func tag(_ text: String, _ fg: Color, _ bg: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 6).fill(bg))
    }

    private func perNote(_ r: RoundResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("每个音 · 右边偏高，左边偏低").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            ForEach(Array(r.noteResults.enumerated()), id: \.offset) { _, n in
                NoteDeviationRow(result: n, tolerance: session.tolerance, proUnits: model.proUnits)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var trailCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("你的音高轨迹").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            PitchLane(points: session.reviewTrail, tolerance: session.tolerance, mode: .review, proUnits: model.proUnits)
                .frame(height: 170)
        }
    }

    @ViewBuilder private var unlockCard: some View {
        if let hint = session.unlockHint {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("距离解锁「\(Curriculum.name(hint.target))」").font(.system(size: 13)).foregroundStyle(Palette.ink2)
                    Spacer()
                    Text("\(hint.percent)%").font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(Palette.brand)
                }
                ProgressView(value: Double(hint.percent), total: 100).tint(Palette.brand)
                Text(hint.text).font(.system(size: 12)).foregroundStyle(Palette.ink3)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .inset(14)
        }
    }

    private var notHeard: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.slash").font(.system(size: 34)).foregroundStyle(Palette.ok)
                .frame(width: 76, height: 76).background(Circle().fill(Palette.okSoft)).padding(.top, 40)
            Text("这次没听到你的声音").font(.system(size: 22, weight: .bold))
            Text("声音太小或离手机太远。靠近一点、戴上耳机，再点「再唱一次」。这次不计入成绩。")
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
        if result.frames < 3 { return "没唱出" }
        return proUnits ? Fmt.signedCents(result.meanCents) : Keys.signed(result.meanCents)
    }

    var body: some View {
        let missed = result.frames < 3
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
                    Rectangle().fill(Color(hex: 0xB7B9CC)).frame(width: 1.5, height: 18).offset(x: half - 0.75)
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
