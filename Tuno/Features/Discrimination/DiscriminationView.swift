import SwiftUI
import TunoKit

/// 听辨训练：5 题，判断第二个音比第一个高还是低。只练耳朵，不开麦克风。
struct DiscriminationView: View {
    static let total = 5

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var round: Round?
    @State private var index = 0
    @State private var picked: Int?
    @State private var outcomes: [Bool] = []
    @State private var finalScore: Int?
    @State private var playing = false
    @State private var playTask: Task<Void, Never>?

    private var answer: Int {
        guard let r = round, r.notes.count == 2 else { return 1 }
        return r.notes[1].midi > r.notes[0].midi ? 1 : -1
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CloseButton {
                    playTask?.cancel()
                    AudioService.shared.stopPlayback()
                    dismiss()
                }
                Spacer()
                Text("听辨训练").font(.system(size: 17, weight: .semibold))
                Spacer()
                Chip(text: "\(min(index + 1, Self.total)) / \(Self.total)")
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            progressBar.padding(.horizontal, 20).padding(.top, 6).frame(maxWidth: Layout.maxColumn)

            ScrollView {
                Group {
                    if let score = finalScore { summary(score) } else { question }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: Layout.maxColumn)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.bg.ignoresSafeArea())
        .onAppear {
            if round == nil { newQuestion() }
        }
        .onDisappear {
            playTask?.cancel()
            AudioService.shared.stopPlayback()
        }
    }

    private var progressBar: some View {
        HStack(spacing: 6) {
            ForEach(0..<Self.total, id: \.self) { i in
                Capsule()
                    .fill(i < outcomes.count ? (outcomes[i] ? Palette.good : Palette.bad) : i == index && finalScore == nil ? Palette.brand : Palette.fill)
                    .frame(height: 4)
            }
        }
    }

    private var question: some View {
        VStack(spacing: 0) {
            Text("第二个音\n比第一个高还是低？")
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(.top, 34)
            Text("只听不唱，练的是耳朵").font(.system(size: 15)).foregroundStyle(Palette.ink2).padding(.top, 8)

            Button(action: play) {
                VStack(spacing: 6) {
                    Image(systemName: playing ? "speaker.wave.2.fill" : "play.fill").font(.system(size: 32)).offset(x: playing ? 0 : 3)
                    Text(playing ? "播放中…" : "再听一遍").font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(Palette.onBrand)
                .frame(width: 150, height: 150)
                .background(Circle().fill(Palette.brand))
                .shadow(color: Palette.glow.opacity(0.35), radius: 20, y: 10)
            }
            .buttonStyle(.plain)
            .disabled(playing)
            .padding(.top, 36)

            HStack(spacing: 12) {
                choice(1, "更高", "arrow.up")
                choice(-1, "更低", "arrow.down")
            }
            .padding(.top, 44)

            Group {
                if let p = picked {
                    if p == answer {
                        Label("听对了", systemImage: "checkmark").foregroundStyle(Palette.good)
                    } else {
                        Text("正确答案是「第二个\(answer == 1 ? "更高" : "更低")」").foregroundStyle(Palette.bad)
                    }
                }
            }
            .font(.system(size: 17, weight: .bold))
            .frame(height: 30)
            .padding(.top, 16)
        }
    }

    private func choice(_ value: Int, _ title: String, _ icon: String) -> some View {
        let state: (border: Color, bg: Color, fg: Color, opacity: Double) = {
            guard let p = picked else { return (Palette.line2, Palette.card, Palette.ink, 1) }
            if value == answer { return (Palette.good, Palette.goodSoft, Palette.good, 1) }
            if value == p { return (Palette.bad, Palette.badSoft, Palette.bad, 1) }
            return (Palette.line, Palette.card, Palette.ink2, 0.5)
        }()
        return Button {
            choose(value)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 26, weight: .semibold))
                Text(title).font(.system(size: 18, weight: .bold))
            }
            .foregroundStyle(state.fg)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(state.bg))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(state.border, lineWidth: picked == nil ? 1.5 : 2))
            .opacity(state.opacity)
        }
        .buttonStyle(.plain)
        .disabled(picked != nil)
        .accessibilityLabel("第二个音\(title)")
    }

    private func summary(_ score: Int) -> some View {
        let correct = outcomes.filter { $0 }.count
        return VStack(spacing: 0) {
            ScoreRing(score: score, tone: Scoring.verdict(for: score).tone, size: 140).padding(.top, 48)
            Text("本轮正确率 \(score)%").font(.system(size: 24, weight: .bold)).padding(.top, 20)
            Text("\(correct) / \(Self.total) 题听对").font(.system(size: 15)).foregroundStyle(Palette.ink2).padding(.top, 4)
            VStack(spacing: 2) {
                Button("再来一轮") { restart() }.buttonStyle(PrimaryButtonStyle())
                Button("完成") { dismiss() }.buttonStyle(TextActionStyle())
            }
            .padding(.top, 40)
        }
    }

    // MARK: 逻辑

    private func newQuestion() {
        round = Curriculum.generateRound(.discriminate, difficulty: model.progress.difficulty, range: model.range)
        picked = nil
        play()
    }

    private func play() {
        guard let r = round else { return }
        playTask?.cancel()
        playing = true
        playTask = Task {
            await AudioService.shared.play(r.notes, bpm: r.bpm)
            if !Task.isCancelled { playing = false }
        }
    }

    private func choose(_ v: Int) {
        guard picked == nil else { return }
        picked = v
        let right = v == answer
        outcomes.append(right)
        if right { Haptics.success() } else { Haptics.error() }
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            if outcomes.count >= Self.total {
                finish()
            } else {
                index += 1
                newQuestion()
            }
        }
    }

    private func finish() {
        let correct = outcomes.filter { $0 }.count
        let score = Int(Stats.jsRound(Double(correct) / Double(Self.total) * 100))
        model.record(RoundResult(stage: .discriminate, label: "听辨训练 \(Self.total) 题", score: score, meanAbsCents: 0,
                                 hitRate: Double(score) / 100, noteResults: [], intervals: [], heard: true, passed: score >= 70))
        finalScore = score
        score >= 70 ? Haptics.success() : Haptics.warning()
    }

    private func restart() {
        index = 0
        outcomes = []
        finalScore = nil
        newQuestion()
    }
}