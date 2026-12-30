import SwiftUI
import TunoKit

/// 单关闭环：听标准音 → 静默想（旋律类按 bpm 数 4 拍进入，其余固定 2 秒）
/// → 独立唱（无参考音，旋律类每拍轻震）→ 结果 / 回放对比。
@MainActor
@Observable
final class PracticeSession {
    enum Phase: Equatable { case listen, silence, sing, result, blocked }

    static let prepareSec = 0.5
    static let tailSec = 0.8
    static let trailSmooth = 0.45
    /// 旋律类 count-in 拍数
    static let countInBeats = 4

    let stage: StageID
    let drill: WeakSpot?
    private(set) var round: Round
    private(set) var difficulty: Int
    private(set) var tolerance: Int
    private(set) var phase: Phase = .listen
    private(set) var countdown = 2
    /// 当前阶段的起点（HostClock 秒）：听 = 第一个音的时刻，唱 = 开口时刻
    private(set) var phaseStart = HostClock.now()
    private(set) var liveCents: Double?
    private(set) var trail: [TrailSample] = []
    private(set) var result: RoundResult?
    private(set) var reviewTrail: [TrailSample] = []
    private(set) var unlockHint: UnlockHint?
    enum ReplayPart: Equatable { case reference, mine }
    /// 回放对比当前在放哪一段；nil = 没在放
    private(set) var replayPart: ReplayPart?
    var isReplaying: Bool { replayPart != nil }
    private(set) var micFailed = false
    private(set) var hasRecording = false

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored private var samples: [Sample] = []
    @ObservationIgnored private var smooth: Double?
    @ObservationIgnored private var flow: Task<Void, Never>?
    @ObservationIgnored private var replayTask: Task<Void, Never>?
    @ObservationIgnored private var inBand = false
    @ObservationIgnored private var lastBandHaptic = 0.0
    @ObservationIgnored private var recordingURL: URL?
    /// 本次练习里用户选的速度，下一题旋律沿用（完整乐句首题默认 0.75×）
    @ObservationIgnored private var preferredSpeed: Double

    init(model: AppModel, request: PracticeRequest) {
        self.model = model
        stage = request.stage
        drill = request.drill
        let d = model.progress.difficulty
        difficulty = d
        tolerance = Curriculum.tolerance(for: d)
        let r = Self.makeRound(stage: request.stage, drill: request.drill, difficulty: d, range: model.range)
        round = r
        preferredSpeed = r.speed
    }

    private static func makeRound(stage: StageID, drill: WeakSpot?, difficulty: Int, range: PitchRange) -> Round {
        if let d = drill {
            return Curriculum.intervalDrill(semitones: d.semitones, direction: d.direction, range: range)
        }
        return Curriculum.generateRound(stage, difficulty: difficulty, range: range)
    }

    var title: String { drill == nil ? Curriculum.name(stage) : "专项加练" }
    var spb: Double { 60 / round.bpm }
    var totalBeats: Double { round.notes.map { $0.start + $0.dur }.max() ?? 1 }
    var stepIndex: Int {
        switch phase {
        case .listen, .blocked: 0
        case .silence: 1
        case .sing: 2
        case .result: 4
        }
    }

    /// 旋律类（短句 / 完整乐句）才有速度选择、按拍 count-in 和每拍轻震；
    /// 长音 / 音程 / 加练保持原有固定 2 秒倒数，不受影响。
    var isMelody: Bool { drill == nil && (stage == .phrase || stage == .challenge) }
    var speed: Double { round.speed }
    /// 倒数显示的总步数：旋律 4 拍，其余 2 → 1 → 0
    var countdownTotal: Int { isMelody ? Self.countInBeats : 2 }
    /// 实时轨迹窗口点数：慢速时按比例加长，看到的拍数不缩水
    var liveCapacity: Int { isMelody ? min(140, Int((70 / max(speed, 0.5)).rounded())) : 70 }

    /// 听的阶段切速度：缩放 Round.bpm 一个点，听和唱同步生效；
    /// 已经在播的标准音停掉按新速度重播同一句，唱前就选好。
    func setSpeed(_ newSpeed: Double) {
        guard isMelody, phase == .listen, newSpeed != round.speed else { return }
        preferredSpeed = newSpeed
        round.setSpeed(newSpeed)
        AudioService.shared.stopPlayback()
        Haptics.cancelScheduled()
        start()
    }

    /// 某个时刻（相对 phaseStart 的秒）落在第几个音；-1 = 不在任何音里
    func noteIndex(at t: Double) -> Int {
        for (i, n) in round.notes.enumerated() {
            let s = n.start * spb - 0.15
            let e = (n.start + n.dur) * spb + 0.25
            if t >= s && t <= e { return i }
        }
        return -1
    }

    /// 界面显示用：最后一个已经开始的音
    func displayIndex(at t: Double) -> Int {
        var idx = 0
        for (i, n) in round.notes.enumerated() where t >= n.start * spb - 0.15 { idx = i }
        return idx
    }

    // MARK: 流程

    func start() {
        flow?.cancel()
        flow = Task { await run() }
    }

    private func run() async {
        resetForRound()
        guard await model.pitch.requestPermission() else {
            phase = .blocked
            return
        }

        // 1. 听（按当前速度；切速度会重播这一段）
        phase = .listen
        phaseStart = HostClock.now() + 0.1
        await AudioService.shared.play(round.notes, bpm: round.bpm)
        guard !Task.isCancelled else { return }

        // 2. 静默想：心里先唱一遍。这时才开麦克风
        phase = .silence
        guard await model.pitch.start(band: CalibrationMath.detectionBand(for: model.range)) else {
            micFailed = true
            phase = .blocked
            return
        }
        if isMelody {
            // 按乐句速度数 4 拍进入：每拍轻震，数完下一拍就是开口，内在拍感先建立
            countdown = Self.countInBeats
            Haptics.countdown(offsets: (0..<Self.countInBeats).map { Double($0) * spb }, lastStrong: false)
            for c in stride(from: Self.countInBeats - 1, through: 1, by: -1) {
                try? await Task.sleep(for: .seconds(spb))
                guard !Task.isCancelled else { return }
                countdown = c
            }
            try? await Task.sleep(for: .seconds(spb))
            guard !Task.isCancelled else { return }
        } else {
            // 长音 / 音程保持原体验：固定 2 秒，倒数 2 → 1 → 0，三下震动一次排好
            countdown = 2
            Haptics.countdown(offsets: [0, 1, 2])
            for c in [1, 0] {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                countdown = c
            }
        }

        // 3. 独立唱。旋律类 count-in 结束即开口（不再加固定准备秒数，拍子不断）；
        //    其余阶段保持 0.5 秒准备。
        let prepare = isMelody ? 0.0 : Self.prepareSec
        phaseStart = HostClock.now() + prepare
        model.pitch.onFrame = { [weak self] f in self?.ingest(f) }
        recordingURL = model.pitch.beginRecording()
        phase = .sing
        if isMelody {
            // 每拍轻震给节拍参照（只震不发声，设置里可关）；第一拍即开口、稍重
            let beatCount = max(1, Int(totalBeats.rounded(.up)))
            Haptics.beats(offsets: (0..<beatCount).map { Double($0) * spb })
        }
        try? await Task.sleep(for: .seconds(prepare + round.seconds + Self.tailSec))
        guard !Task.isCancelled else { return }

        // 4. 看结果
        finish()
    }

    private func resetForRound() {
        samples = []
        smooth = nil
        trail = []
        liveCents = nil
        result = nil
        reviewTrail = []
        unlockHint = nil
        micFailed = false
        hasRecording = false
        inBand = false
        countdown = countdownTotal
    }

    private func ingest(_ f: PitchFrame) {
        guard phase == .sing else { return }
        let t = f.t - phaseStart
        samples.append(Sample(t: t, freq: f.freq, rms: f.rms))
        // 按音符的真实起止归属：稳定段画粗线，起音 / 换音过渡段画浅色细线连接，
        // 短音轨迹不再整段消失。偏差超过 600¢ 的帧多半是误检，断开不画尖刺。
        if let freq = f.freq,
           let note = round.notes.first(where: { t >= $0.start * spb && t <= ($0.start + $0.dur) * spb }) {
            let c = Music.cents(freq, target: note.midi)
            if abs(c) <= 600 {
                let w = Scoring.stableWindow(note, bpm: round.bpm)
                let sm = smooth.map { $0 + Self.trailSmooth * (c - $0) } ?? c
                smooth = sm
                if t >= w.start && t <= w.end {
                    liveCents = sm
                    appendTrail(TrailSample(cents: sm))
                    bandFeedback(sm)
                } else {
                    appendTrail(TrailSample(cents: sm, isTransition: true))
                }
                return
            }
        }
        smooth = nil
        liveCents = nil
        appendTrail(.gap)
    }

    private func appendTrail(_ v: TrailSample) {
        trail.append(v)
        if trail.count > 900 { trail.removeFirst(trail.count - 900) }
    }

    /// 从带外唱进绿带时轻震一下（最多 0.6 秒一次）
    private func bandFeedback(_ c: Double) {
        let inside = abs(c) <= Double(tolerance)
        let now = HostClock.now()
        if inside && !inBand && now - lastBandHaptic > 0.6 {
            Haptics.soft()
            lastBandHaptic = now
        }
        inBand = inside
    }

    private func finish() {
        model.pitch.onFrame = nil
        model.pitch.endRecording()
        model.pitch.stop()
        hasRecording = recordingURL != nil
        let r = Scoring.scoreRound(stage: stage, label: round.label, notes: round.notes, samples: samples,
                                   bpm: round.bpm, tolerance: tolerance, speed: round.speed)
        result = r
        reviewTrail = Trail.downsample(trail)
        // 没听到声音（权限 / 设备问题）不计入成绩，免得误伤难度和统计
        if r.heard { model.record(r) }
        unlockHint = model.progress.unlockHint(after: stage)
        phase = .result
        if !r.heard { Haptics.error() } else if r.score >= 70 { Haptics.success() } else { Haptics.warning() }
    }

    // MARK: 结果页操作

    /// 回放对比：先放标准音（与练习同一速度），停 0.3 秒，再放你的录音
    func replay() {
        guard !isReplaying else { return }
        replayPart = .reference
        replayTask = Task {
            await AudioService.shared.play(round.notes, bpm: round.bpm)
            if !Task.isCancelled, let url = recordingURL {
                try? await Task.sleep(for: .seconds(0.3))
                if !Task.isCancelled {
                    replayPart = .mine
                    await AudioService.shared.playRecording(url)
                }
            }
            if !Task.isCancelled { replayPart = nil }
        }
    }

    func next() {
        stopAudio()
        difficulty = model.progress.difficulty
        tolerance = Curriculum.tolerance(for: difficulty)
        round = Self.makeRound(stage: stage, drill: drill, difficulty: difficulty, range: model.range)
        if isMelody { round.setSpeed(preferredSpeed) }
        start()
    }

    func retry() {
        stopAudio()
        start()
    }

    func close() {
        flow?.cancel()
        stopAudio()
        model.pitch.onFrame = nil
        model.pitch.stop()
    }

    private func stopAudio() {
        replayTask?.cancel()
        replayPart = nil
        AudioService.shared.stopPlayback()
        Haptics.cancelScheduled()
    }
}
