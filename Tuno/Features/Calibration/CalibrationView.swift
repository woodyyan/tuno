import SwiftUI
import TunoKit

/// 音域校准：用最舒服的音高唱 3 秒「啊」，取中位数 ±8 个半音作为练习音域。
struct CalibrationView: View {
    enum Mode { case onboarding, settings }
    enum Phase { case idle, singing, done }

    let mode: Mode
    var onFinish: () -> Void

    @Environment(AppModel.self) private var model
    @State private var phase: Phase = .idle
    @State private var startedAt = Date()
    @State private var collected: [Double] = []
    @State private var currentMidi: Int?
    @State private var levels = [Double](repeating: 0.05, count: 9)
    @State private var median: Int?
    @State private var timer: Task<Void, Never>?

    static let seconds = 3.0

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                content
                    .padding(.horizontal, 24)
                    .frame(maxWidth: Layout.maxColumn)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            bottomBar
        }
        .background(Palette.bg.ignoresSafeArea())
        .onDisappear(perform: stopListening)
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            Button(mode == .onboarding ? "跳过" : "取消") {
                stopListening()
                onFinish()
            }
            .font(.system(size: 17))
            .frame(width: 64, alignment: .leading)
            Spacer()
            Text("音域校准").font(.system(size: 17, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 64, height: 1)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }

    // MARK: 内容

    @ViewBuilder private var content: some View {
        switch phase {
        case .idle: idle
        case .singing: singing
        case .done: done
        }
    }

    private var idle: some View {
        VStack(spacing: 0) {
            Text("用最舒服的音高\n唱一个「啊——」")
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(.top, 22)
            Text("稳稳保持 3 秒")
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink2)
                .padding(.top, 8)
            ZStack {
                Circle().stroke(Palette.brandSoft, lineWidth: 10)
                Circle().fill(Palette.brand.opacity(0.05)).padding(24)
                BrandMark().frame(width: 74, height: 96)
            }
            .frame(width: 240, height: 240)
            .padding(.top, 36)
            if model.progress.range != nil {
                Text("当前练习音域 \(Fmt.range(model.range))")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.ink2)
                    .padding(.top, 24)
            }
            Text("校准后，每关的标准音都会落在你唱得最舒服的区间里。")
                .font(.system(size: 14))
                .foregroundStyle(Palette.ink3)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
            if model.pitch.permission == .denied {
                PermissionCard().padding(.top, 20)
            }
        }
    }

    private var singing: some View {
        VStack(spacing: 0) {
            Text("用最舒服的音高\n唱一个「啊——」")
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(.top, 22)
            Text("稳稳保持 3 秒")
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink2)
                .padding(.top, 8)
            TimelineView(.animation) { ctx in
                let elapsed = ctx.date.timeIntervalSince(startedAt)
                let p = (elapsed / Self.seconds).clamped(0, 1)
                ZStack {
                    Circle().stroke(Palette.brandSoft, lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: p)
                        .stroke(Palette.brand, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Circle().fill(Palette.brand.opacity(0.05)).padding(24)
                    Circle().fill(Palette.brand.opacity(0.07)).padding(44)
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Circle().fill(Palette.bad).frame(width: 8, height: 8)
                            Text("正在听").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.bad)
                        }
                        Text(currentMidi.map(Music.noteName) ?? "--")
                            .font(.system(size: 64, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(currentMidi.map(Music.solfege) ?? " ")
                            .font(.system(size: 17))
                            .foregroundStyle(Palette.ink2)
                    }
                }
                .frame(width: 260, height: 260)
                .padding(.top, 36)
                .overlay(alignment: .bottom) {
                    Text("还剩 \(max(1, Int((Self.seconds - elapsed).rounded(.up)))) 秒")
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                        .offset(y: 96)
                }
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(levels.indices, id: \.self) { i in
                    Capsule()
                        .fill(levels[i] > 0.6 ? Palette.brand : levels[i] > 0.3 ? Palette.brand2 : Palette.brandLine)
                        .frame(width: 5, height: 8 + 28 * levels[i])
                }
            }
            .frame(height: 36, alignment: .bottom)
            .animation(.easeOut(duration: 0.08), value: levels)
            .padding(.top, 30)
            Color.clear.frame(height: 44)
            Text("声音太小？靠近手机，或戴上耳机再试")
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink3)
        }
    }

    private var done: some View {
        VStack(spacing: 0) {
            if let m = median {
                let r = CalibrationMath.range(around: m)
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Palette.good)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Palette.goodSoft))
                    .padding(.top, 36)
                Text("你的舒适音").font(.system(size: 15)).foregroundStyle(Palette.ink3).padding(.top, 20)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Music.noteName(m)).font(.system(size: 56, weight: .bold))
                    Text(Music.solfege(m)).font(.system(size: 24, weight: .medium)).foregroundStyle(Palette.ink3)
                }
                HStack(spacing: 4) {
                    Text("练习音域设为")
                    Text(Fmt.range(r)).fontWeight(.bold).foregroundStyle(Palette.brandInk)
                }
                .font(.system(size: 16))
                .foregroundStyle(Palette.ink2)
                .padding(.top, 6)
                MiniKeyboard(range: r, center: m)
                    .frame(height: 116)
                    .padding(.top, 30)
                HStack(spacing: 16) {
                    legend(Palette.brand, "舒适音")
                    legend(Palette.brandLine, model.proUnits ? "练习音域（±8 个半音）" : "练习音域（上下各 8 个琴键）")
                }
                .padding(.top, 10)
                Text("以后每关的标准音都落在这段里，\n不会让你够不着。")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 22)
            } else {
                Image(systemName: "ear.trianglebadge.exclamationmark")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Palette.ok)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(Palette.okSoft))
                    .padding(.top, 48)
                Text("没听清").font(.system(size: 28, weight: .bold)).padding(.top, 20)
                Text("环境太安静或声音太小。靠近手机、戴上耳机，再唱一次。")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(text).font(.system(size: 13)).foregroundStyle(Palette.ink2)
        }
    }

    // MARK: 底部按钮

    @ViewBuilder private var bottomBar: some View {
        VStack(spacing: 6) {
            switch phase {
            case .idle:
                Button("开始唱 3 秒") { Task { await begin() } }
                    .buttonStyle(PrimaryButtonStyle())
            case .singing:
                Button("正在听…") {}
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(true)
            case .done:
                if let m = median {
                    Button("就用它") {
                        model.setRange(CalibrationMath.range(around: m), median: m)
                        onFinish()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button("重唱一次") { Task { await begin() } }
                        .buttonStyle(TextActionStyle())
                } else {
                    Button("再来一次") { Task { await begin() } }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: Layout.maxColumn)
    }

    // MARK: 逻辑

    private func begin() async {
        guard await model.pitch.requestPermission() else {
            phase = .idle
            return
        }
        collected = []
        currentMidi = nil
        median = nil
        model.pitch.onFrame = { frame in handle(frame) }
        guard await model.pitch.start() else { return }
        startedAt = Date()
        phase = .singing
        Haptics.tick()
        timer?.cancel()
        timer = Task {
            try? await Task.sleep(for: .seconds(Self.seconds))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func handle(_ f: PitchFrame) {
        var next = levels
        next.removeFirst()
        next.append(min(1, f.rms * 14))
        levels = next
        if let freq = f.freq, f.clarity >= 0.6 {
            let m = Music.freqToMidi(freq)
            collected.append(m)
            currentMidi = Int(m.rounded())
        }
    }

    private func finish() {
        stopListening()
        median = CalibrationMath.median(collected)
        phase = .done
        median == nil ? Haptics.warning() : Haptics.success()
    }

    private func stopListening() {
        timer?.cancel()
        timer = nil
        model.pitch.onFrame = nil
        model.pitch.stop()
    }
}