import AVFoundation
import TunoKit

enum HostClock {
    /// 与 AVAudioTime.hostTime 同一时基的秒数
    static func now() -> Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }
}

enum AudioError: Error { case noInput, engine }

/// 音频会话 + 两台引擎：
/// - playback：合成钢琴音 + 回放录音，常驻；
/// - capture：只在唱的时候建立，用完即拆 —— 麦克风橙点只在真正录音时出现。
///
/// 会话固定为 playAndRecord + defaultToSpeaker：标准音走扬声器、不受静音键影响。
///
/// 线程：所有 AVAudioSession / AVAudioEngine 操作都在专用串行队列 queue 上执行。
/// setCategory、setActive、engine.start 会同步等待系统音频服务，放在主线程会卡 UI
/// （Xcode 运行时检查会报「can lead to UI unresponsiveness」）。
/// 串行队列同时保证「先停再开」之类的调用顺序。
final class AudioService: @unchecked Sendable {
    static let shared = AudioService()

    private let queue = DispatchQueue(label: "app.tuno.audio", qos: .userInitiated)

    // 以下状态只在 queue 上访问
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var synth: ToneSynth?
    private var built = false
    private var captureEngine: AVAudioEngine?
    private var capture: CaptureProcessor?

    private var observers: [NSObjectProtocol] = []

    private init() {}

    func bootstrap() {
        observe()
        queue.async {
            self.configureSession()
            self.buildGraph()
            self.startEngine()
        }
    }

    func resume() {
        queue.async {
            self.configureSession()
            self.startEngine()
        }
    }

    private func onQueue<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { cont in
            queue.async { cont.resume(returning: work()) }
        }
    }

    private func onQueueThrowing<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            queue.async { cont.resume(with: Result { try work() }) }
        }
    }

    // MARK: 会话与引擎（只在 queue 上调用）

    private func configureSession() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            // iOS 默认在麦克风录音期间禁用震动（防振动被麦克风拾到）：
            // 「想」倒数是在开麦之后触发的，不开这个开关三下全被系统吞掉；
            // 唱完的震动在关麦之后，所以一直正常。必须在 setActive 之前设置。
            try s.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try s.setPreferredIOBufferDuration(0.01)
            try s.setActive(true)
        } catch {
            print("[Audio] session error: \(error)")
        }
    }

    private func buildGraph() {
        guard !built else { return }
        built = true
        let hw = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = hw > 0 ? hw : 48_000
        let synth = ToneSynth(sampleRate: rate)
        self.synth = synth
        let fmt = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let source = AVAudioSourceNode(format: fmt, renderBlock: ToneSynth.renderBlock(synth))
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: fmt)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: fmt)
    }

    @discardableResult
    private func startEngine() -> Bool {
        if engine.isRunning { return true }
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            print("[Audio] engine start error: \(error)")
            return false
        }
    }

    private func observe() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.resume()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.resume()
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] note in
            let changed = note.object as AnyObject?
            self?.queue.async {
                guard let self else { return }
                if let e = changed as? AVAudioEngine, e === self.captureEngine, let p = self.capture {
                    try? self.startCaptureNow(p)
                } else {
                    self.startEngine()
                }
            }
        })
    }

    // MARK: 播放

    var headphonesConnected: Bool {
        let wired: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .usbAudio]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { wired.contains($0.portType) }
    }

    /// 播放一组音符，返回时整句已经播完（含 0.45 s 余音）
    func play(_ notes: [Note], bpm: Double) async {
        await onQueue {
            self.startEngine()
            self.synth?.schedule(notes, bpm: bpm)
        }
        let total = notes.map { ($0.start + $0.dur) * 60 / bpm }.max() ?? 0
        try? await Task.sleep(for: .seconds(total + 0.45))
    }

    func playRecording(_ url: URL) async {
        let seconds: Double? = await onQueue {
            guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
            self.startEngine()
            self.player.stop()
            self.engine.connect(self.player, to: self.engine.mainMixerNode, format: file.processingFormat)
            // 按文件时长等待，不依赖完成回调（stop 时回调时机不稳定）
            self.player.scheduleFile(file, at: nil, completionHandler: nil)
            self.player.play()
            return Double(file.length) / file.processingFormat.sampleRate
        }
        guard let seconds else { return }
        try? await Task.sleep(for: .seconds(seconds + 0.1))
    }

    func stopPlayback() {
        queue.async {
            self.synth?.stopAll()
            self.player.stop()
        }
    }

    // MARK: 采集

    func startCapture(_ processor: CaptureProcessor) async throws {
        try await onQueueThrowing { try self.startCaptureNow(processor) }
    }

    func stopCapture() {
        queue.async { self.stopCaptureNow() }
    }

    private func startCaptureNow(_ processor: CaptureProcessor) throws {
        stopCaptureNow()
        let e = AVAudioEngine()
        let input = e.inputNode
        let fmt = input.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { throw AudioError.noInput }
        processor.configure(format: fmt)
        input.installTap(onBus: 0, bufferSize: 1024, format: fmt, block: CaptureProcessor.tapBlock(processor))
        e.prepare()
        do {
            try e.start()
        } catch {
            input.removeTap(onBus: 0)
            throw AudioError.engine
        }
        captureEngine = e
        capture = processor
        startEngine()
    }

    private func stopCaptureNow() {
        captureEngine?.inputNode.removeTap(onBus: 0)
        captureEngine?.stop()
        captureEngine = nil
        capture = nil
    }
}
