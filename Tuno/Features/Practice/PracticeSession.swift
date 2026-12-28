import SwiftUI
import TunoKit

/// 单关闭环：听标准音 → 静默 2 秒 → 独立唱（无参考音）→ 结果 / 回放对比。
/// 流程与时序沿用网页版 PracticeScreen.tsx。
@MainActor
@Observable
final class PracticeSession {
    enum Phase: Equatable { case listen, silence, sing, result, blocked }

    static let prepareSec = 0.5
    static let tailSec = 0.8
    static let trailSmooth = 0.45
    static let liveCapacity = 70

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
    private(set) var trail: [Double] = []
    private(set) var result: RoundResult?
    private(set) var reviewTrail: [Double] = []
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

    init(model: AppModel, request: PracticeRequest) {
        self.model = model
        stage = request.stage
        drill = request.drill
        let d = model.progress.difficulty
        difficulty = d
        tolerance = Curriculum.tolerance(for: d)
        round = Self.makeRound(stage: request.stage, drill: request.drill, difficulty: d, range: model.range)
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

        // 1. 听
        phase = .listen
        phaseStart = HostClock.now() + 0.1
        await AudioService.shared.play(round.notes, bpm: round.bpm)
        guard !Task.isCancelled else { return }

        // 2. 静默 2 秒：心里先唱一遍。这时才开麦克风
        phase = .silence
        countdown = 2
        guard await model.pitch.start(band: CalibrationMath.detectionBand(for: model.range)) else {
            micFailed = true
            phase = .blocked
            return
        }
        // 倒数 2 → 1 → 0：三下震动一次排好（0 / 1 / 2 秒），最后一下更重 = 开口
        Haptics.countdown(offsets: [0, 1, 2])
        for c in [1, 0] {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            countdown = c
        }

        // 3. 独立唱：0.5 秒准备后开始计时
        phaseStart = HostClock.now() + Self.prepareSec
        model.pitch.onFrame = { [weak self] f in self?.ingest(f) }
        recordingURL = model.pitch.beginRecording()
        phase = .sing
        try? await Task.sleep(for: .seconds(Self.prepareSec + round.seconds + Self.tailSec))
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
        countdown = 2
    }

    private func ingest(_ f: PitchFrame) {
        guard phase == .sing else { return }
        let t = f.t - phaseStart
        samples.append(Sample(t: t, freq: f.freq, rms: f.rms))
        let idx = noteIndex(at: t)
        if idx >= 0, let freq = f.freq {
            let note = round.notes[idx]
            let w = Scoring.stableWindow(note, bpm: round.bpm)
            // 只画音符的稳定段：起音滑音、换音过渡处断开，避免尖刺
            if t >= w.start && t <= w.end {
                let c = Music.cents(freq, target: note.midi)
                let sm = smooth.map { $0 + Self.trailSmooth * (c - $0) } ?? c
                smooth = sm
                liveCents = sm
                appendTrail(sm)
                bandFeedback(sm)
                return
            }
        }
        smooth = nil
        appendTrail(.nan)
    }

    private func appendTrail(_ v: Double) {
        trail.append(v)
        if trail.count > 600 { trail.removeFirst(trail.count - 600) }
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
                                   bpm: round.bpm, tolerance: tolerance)
        result = r
        reviewTrail = Trail.downsample(trail)
        // 没听到声音（权限 / 设备问题）不计入成绩，免得误伤难度和统计
        if r.heard { model.record(r) }
        unlockHint = model.progress.unlockHint(after: stage)
        phase = .result
        if !r.heard { Haptics.error() } else if r.score >= 70 { Haptics.success() } else { Haptics.warning() }
    }

    // MARK: 结果页操作

    /// 回放对比：先放标准音，停 0.3 秒，再放你的录音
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
    }
}
