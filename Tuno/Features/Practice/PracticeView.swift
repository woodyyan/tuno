import SwiftUI
import TunoKit

struct PracticeView: View {
    let request: PracticeRequest
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var session: PracticeSession?
    @State private var width: CGFloat = 390

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            if let session {
                PracticeContent(session: session, wide: width >= Layout.wide) {
                    session.close()
                    dismiss()
                }
            }
        }
        .readWidth($width)
        .onAppear {
            guard session == nil else { return }
            Haptics.prepare()
            let s = PracticeSession(model: model, request: request)
            session = s
            s.start()
        }
        .onDisappear { session?.close() }
    }
}

private struct PracticeContent: View {
    let session: PracticeSession
    let wide: Bool
    let close: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CloseButton(action: close)
                Spacer()
                Text(session.title).font(.system(size: 17, weight: .semibold))
                Spacer()
                Chip(text: "难度 \(session.difficulty)")
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            StepBar(current: session.stepIndex)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .frame(maxWidth: Layout.maxContent)

            Group {
                switch session.phase {
                case .listen: ListenPhase(session: session)
                case .silence: SilencePhase(session: session)
                case .sing: SingPhase(session: session, wide: wide)
                case .result: ResultPhase(session: session, wide: wide, close: close)
                case .blocked: BlockedPhase(session: session, close: close)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: session.phase)
        }
    }
}

// MARK: 1. 听

private struct ListenPhase: View {
    let session: PracticeSession
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                TargetCard(round: session.round, proUnits: model.proUnits).padding(.top, 20)
                if model.headphoneReminder && !AudioService.shared.headphonesConnected {
                    Label("戴耳机、清唱，效果最好", systemImage: "headphones")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.ink2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Palette.bg))
                        .padding(.top, 12)
                }
                PulseRings().frame(width: 200, height: 200).padding(.top, 26)
                Text("正在播放标准音").font(.system(size: 22, weight: .bold)).padding(.top, 22)
                Text("先把它记住，别急着跟唱").font(.system(size: 15)).foregroundStyle(Palette.ink2).padding(.top, 4)
                if session.isMelody {
                    // 速度在听的时候选好，听和唱同步；切换会按新速度重播这一句
                    VStack(spacing: 6) {
                        Picker("速度", selection: Binding(get: { session.speed }, set: { session.setSpeed($0) })) {
                            ForEach(Curriculum.speedOptions, id: \.self) { s in
                                Text(Round.speedText(s)).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 280)
                        Text(session.speed < 0.999 ? "慢速练习，成绩会标注速度，不计难度晋升" : "原速，成绩计入难度晋升")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.ink3)
                    }
                    .padding(.top, 16)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("每个音的长短").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                    TimelineView(.periodic(from: .now, by: 0.05)) { _ in
                        let t = HostClock.now() - session.phaseStart
                        let idx = session.noteIndex(at: t)
                        NoteTimeline(notes: session.round.notes, activeIndex: idx >= 0 ? idx : nil)
                    }
                }
                .padding(.top, 30)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: Layout.maxColumn)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Text("播完自动进入下一步")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink3)
                .padding(.bottom, 16)
        }
    }
}

struct TargetCard: View {
    let round: Round
    var proUnits = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("本关目标").font(.system(size: 13)).foregroundStyle(Palette.ink3)
            Text(DisplayLabel.round(round, pro: proUnits)).font(.system(size: 24, weight: .bold)).lineLimit(2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(round.notes.prefix(16).enumerated()), id: \.offset) { i, n in
                        if i > 0 && round.notes.count <= 3 {
                            Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(Palette.ink3)
                        }
                        Text(Music.noteLabel(n.midi))
                            .font(.system(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.card))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.line))
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inset(18)
    }
}

// MARK: 2. 静默

private struct SilencePhase: View {
    let session: PracticeSession
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("心里先唱一遍").font(.system(size: 24, weight: .bold)).padding(.top, 40)
                Text(session.isMelody ? "跟着拍子数，数完就开口" : "数到 0 就开口，慢半拍也没关系")
                    .font(.system(size: 15)).foregroundStyle(Palette.ink2).padding(.top, 4)
                CountdownArcs(count: session.countdown, total: session.countdownTotal).frame(width: 240, height: 240).padding(.top, 36)
                if model.hapticsOn {
                    HStack(spacing: 6) {
                        Image(systemName: "iphone.radiowaves.left.and.right").foregroundStyle(Palette.brandInk)
                        Text("每数一下轻震一次，可以闭眼").foregroundStyle(Palette.ink2)
                    }
                    .font(.system(size: 14))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Palette.bg))
                    .padding(.top, 32)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("节奏").font(.system(size: 13)).foregroundStyle(Palette.ink3)
                    NoteTimeline(notes: session.round.notes, showLabels: false, height: 36)
                }
                .opacity(0.6)
                .padding(.top, 28)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: Layout.maxColumn)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Text(model.pitch.isRunning ? "麦克风已就绪" : "正在连接麦克风…")
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink3)
                .padding(.bottom, 16)
        }
    }
}

// MARK: 3. 唱

private struct SingPhase: View {
    let session: PracticeSession
    let wide: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
            let t = HostClock.now() - session.phaseStart
            let preparing = t < 0
            let idx = session.displayIndex(at: max(0, t))
            let notes = session.round.notes
            let target = notes[idx]
            let remain = preparing ? 0 : max(0, (target.start + target.dur) * session.spb - t)
            let next = idx + 1 < notes.count ? notes[idx + 1] : nil

            let header = HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(preparing ? "准备" : "现在唱").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.brandInk)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Music.noteName(target.midi)).font(.system(size: 60, weight: .bold)).monospacedDigit()
                        Text(Music.solfege(target.midi)).font(.system(size: 24, weight: .medium)).foregroundStyle(Palette.ink3)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if !preparing && remain > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(String(format: "%.1f", remain)).font(.system(size: 22, weight: .bold)).monospacedDigit()
                            Text("秒").font(.system(size: 14)).foregroundStyle(Palette.ink3)
                        }
                    }
                    Text(preparing ? "先吸口气" : next.map { "接着唱 \(Music.noteName($0.midi))" } ?? "最后一个音")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.ink3)
                }
                .padding(.bottom, 8)
            }

            let lane = PitchLane(points: Array(session.trail.suffix(session.liveCapacity)),
                                 tolerance: session.tolerance,
                                 mode: .live(capacity: session.liveCapacity, current: session.liveCents),
                                 proUnits: model.proUnits)

            let feedback = Group {
                if let c = session.liveCents {
                    let fb = Feedback.live(c, tolerance: session.tolerance)
                    HStack(spacing: 8) {
                        Circle().fill(Palette.tone(fb.tone)).frame(width: 10, height: 10)
                        Text(fb.text).font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.tone(fb.tone))
                    }
                } else {
                    Text(preparing ? "慢半拍开口也没关系" : "开口唱吧").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.ink3)
                }
            }
            .frame(height: 26)

            let timeline = NoteTimeline(notes: notes, playheadBeat: preparing ? nil : t / session.spb, height: 36)

            let recording = HStack(spacing: 8) {
                Circle().fill(Palette.bad).frame(width: 9, height: 9)
                Text("录音中 " + String(format: "0:%04.1f", max(0, t))).font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.ink2)
            }

            if wide {
                HStack(alignment: .top, spacing: 24) {
                    lane.frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        feedback
                        timeline
                        Spacer()
                        recording
                    }
                    .frame(width: 320)
                }
                .padding(20)
                .frame(maxWidth: Layout.maxContent)
            } else {
                VStack(spacing: 14) {
                    header.padding(.top, 14)
                    lane.frame(minHeight: 200, maxHeight: 300)
                    feedback
                    timeline
                    Spacer(minLength: 8)
                    recording.padding(.bottom, 12)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: Layout.maxColumn)
            }
        }
    }
}

// MARK: 无法开始

private struct BlockedPhase: View {
    let session: PracticeSession
    let close: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            if model.pitch.permission == .denied {
                PermissionCard()
            } else {
                Image(systemName: "mic.badge.xmark").font(.system(size: 36)).foregroundStyle(Palette.ok)
                Text("麦克风没能打开").font(.system(size: 22, weight: .bold))
                Text("可能被别的 App 占用了（比如正在通话或录音）。关掉它再试一次。")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                Button("再试一次") { session.retry() }.buttonStyle(PrimaryButtonStyle())
            }
            Button("返回", action: close).buttonStyle(TextActionStyle(color: Palette.ink2))
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: Layout.maxColumn)
    }
}