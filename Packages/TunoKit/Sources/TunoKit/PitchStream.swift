import Foundation

public struct PitchFrame: Sendable, Equatable {
    /// 帧时间（秒，与 PitchStream.process 传入的时钟同一时基）
    public var t: Double
    public var freq: Double?
    public var clarity: Double
    public var rms: Double

    public init(t: Double, freq: Double?, clarity: Double, rms: Double) {
        self.t = t
        self.freq = freq
        self.clarity = clarity
        self.rms = rms
    }
}

/// 把麦克风的连续采样切成等间隔的检测帧。
///
/// 参数沿用网页版 detector.ts：2 倍降采样、2048 点窗口、静音门限 0.006、清晰度 ≥ 0.55、70–1100 Hz。
/// 网页版每 60 ms 检测一次；原生端按采样位置定点出帧，默认 30 ms 一帧，时间戳精确到采样点。
/// 非线程安全：由调用方保证串行访问。
public final class PitchStream {
    public static let silenceRMS = 0.006
    public static let minClarity = 0.55

    public let sampleRate: Double
    public let factor: Int
    public let windowRaw: Int
    public let hopSamples: Int
    private let yin: YinDetector
    private var ring: [Float] = []
    private var sinceHop = 0
    private var down: [Float]

    public init(sampleRate: Double, hopSeconds: Double = 0.03) {
        self.sampleRate = sampleRate
        factor = sampleRate >= 32000 ? 2 : 1
        windowRaw = 2048 * factor
        hopSamples = max(1, Int(sampleRate * hopSeconds))
        yin = YinDetector(sampleRate: sampleRate / Double(factor))
        down = [Float](repeating: 0, count: 2048)
        ring.reserveCapacity(windowRaw * 2)
    }

    public func setRange(minFreq: Double, maxFreq: Double) {
        yin.setRange(minFreq: minFreq, maxFreq: maxFreq)
    }

    public func reset() {
        ring.removeAll(keepingCapacity: true)
        sinceHop = 0
    }

    /// - Parameters:
    ///   - input: 单声道采样
    ///   - startTime: input[0] 对应的时间（秒）
    public func process(_ input: UnsafeBufferPointer<Float>, startTime: Double) -> [PitchFrame] {
        var frames: [PitchFrame] = []
        var idx = 0
        while idx < input.count {
            let take = min(hopSamples - sinceHop, input.count - idx)
            ring.append(contentsOf: input[idx..<(idx + take)])
            idx += take
            sinceHop += take
            if ring.count > windowRaw { ring.removeFirst(ring.count - windowRaw) }
            if sinceHop >= hopSamples {
                sinceHop = 0
                if ring.count == windowRaw {
                    frames.append(analyze(t: startTime + Double(idx) / sampleRate))
                }
            }
        }
        return frames
    }

    public func process(_ input: [Float], startTime: Double) -> [PitchFrame] {
        input.withUnsafeBufferPointer { process($0, startTime: startTime) }
    }

    private func analyze(t: Double) -> PitchFrame {
        let n = windowRaw / factor
        if factor == 2 {
            for i in 0..<n { down[i] = (ring[2 * i] + ring[2 * i + 1]) / 2 }
        } else {
            for i in 0..<n { down[i] = ring[i] }
        }
        let rms = YinDetector.rms(down)
        var freq: Double?
        var clarity = 0.0
        if rms > Self.silenceRMS, let r = yin.detect(down),
           r.clarity >= Self.minClarity, r.freq > 70, r.freq < 1100 {
            freq = r.freq
            clarity = r.clarity
        }
        return PitchFrame(t: t, freq: freq, clarity: clarity, rms: rms)
    }
}
