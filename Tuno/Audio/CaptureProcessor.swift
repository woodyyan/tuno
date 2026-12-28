import AVFoundation
import TunoKit

/// 麦克风 tap 回调里运行：切帧 → YIN → 回调；同时把原始采样写进录音文件（用于回放对比）。
final class CaptureProcessor: @unchecked Sendable {
    private let lock = NSLock()
    private var stream: PitchStream?
    private var band: (min: Double, max: Double) = (80, 1000)
    private var format: AVAudioFormat?
    private var file: AVAudioFile?
    private let onFrames: @Sendable ([PitchFrame]) -> Void

    init(onFrames: @escaping @Sendable ([PitchFrame]) -> Void) {
        self.onFrames = onFrames
    }

    func configure(format: AVAudioFormat) {
        lock.withLock {
            self.format = format
            let s = PitchStream(sampleRate: format.sampleRate)
            s.setRange(minFreq: band.min, maxFreq: band.max)
            stream = s
            file = nil
        }
    }

    func setBand(min: Double, max: Double) {
        lock.withLock {
            band = (min, max)
            stream?.setRange(minFreq: min, maxFreq: max)
        }
    }

    func startRecording(to url: URL) throws {
        try lock.withLock {
            guard let f = format else { throw AudioError.noInput }
            file = try AVAudioFile(forWriting: url, settings: f.settings, commonFormat: f.commonFormat, interleaved: f.isInterleaved)
        }
    }

    func stopRecording() {
        lock.withLock { file = nil }
    }

    func handle(_ buffer: AVAudioPCMBuffer, _ when: AVAudioTime) {
        guard let ch = buffer.floatChannelData else { return }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return }
        let sr = buffer.format.sampleRate
        let start = when.isHostTimeValid ? AVAudioTime.seconds(forHostTime: when.hostTime) : HostClock.now() - Double(n) / sr
        let frames: [PitchFrame] = lock.withLock {
            if let f = file { try? f.write(from: buffer) }
            return stream?.process(UnsafeBufferPointer(start: ch[0], count: n), startTime: start) ?? []
        }
        if !frames.isEmpty { onFrames(frames) }
    }

    static func tapBlock(_ p: CaptureProcessor) -> AVAudioNodeTapBlock {
        { buffer, when in p.handle(buffer, when) }
    }
}
