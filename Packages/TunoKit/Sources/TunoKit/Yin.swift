import Accelerate
import Foundation

/// YIN 基频检测。与网页版 src/lib/yin.ts 逐行对应；差分函数改用 vDSP 加速。
public final class YinDetector {
    public let sampleRate: Double
    public let threshold: Float
    private var minTau: Int
    private var maxTau: Int
    private var bufferLength = 2048
    private var d: [Float]
    private var cmnd: [Float]

    public init(sampleRate: Double, threshold: Double = 0.12, minFreq: Double = 80, maxFreq: Double = 1000) {
        self.sampleRate = sampleRate
        self.threshold = Float(threshold)
        d = [Float](repeating: 0, count: 2048)
        cmnd = [Float](repeating: 0, count: 2048)
        minTau = 2
        maxTau = 3
        minTau = tauFor(maxFreq)
        maxTau = tauFor(minFreq)
    }

    private func tauFor(_ freq: Double) -> Int {
        let tau = Int(Stats.jsRound(sampleRate / freq))
        return min(max(tau, 2), bufferLength / 2 - 1)
    }

    public func setRange(minFreq: Double, maxFreq: Double) {
        minTau = tauFor(maxFreq)
        maxTau = tauFor(minFreq)
        if maxTau <= minTau { maxTau = minTau + 1 }
    }

    private func ensure(_ size: Int) {
        if bufferLength != size || d.count != size {
            bufferLength = size
            d = [Float](repeating: 0, count: size)
            cmnd = [Float](repeating: 0, count: size)
        }
    }

    public func detect(_ input: [Float]) -> (freq: Double, clarity: Double)? {
        ensure(input.count)
        let n = input.count
        let maxTau = min(self.maxTau, n / 2 - 1)
        guard maxTau > minTau else { return nil }

        input.withUnsafeBufferPointer { p in
            guard let base = p.baseAddress else { return }
            for tau in 0...maxTau {
                var sum: Float = 0
                vDSP_distancesq(base, 1, base + tau, 1, &sum, vDSP_Length(n - tau))
                d[tau] = sum
            }
        }

        cmnd[0] = 1
        var running = 0.0
        for tau in 1...maxTau {
            running += Double(d[tau])
            if tau < minTau {
                cmnd[tau] = .infinity
                continue
            }
            cmnd[tau] = running == 0 ? .infinity : Float(Double(d[tau]) * Double(tau) / running)
        }

        var bestTau = -1
        var tau = minTau
        while tau < maxTau {
            if cmnd[tau] < threshold {
                while tau + 1 < maxTau && cmnd[tau + 1] < cmnd[tau] { tau += 1 }
                bestTau = tau
                break
            }
            tau += 1
        }
        if bestTau < 0 {
            var minValue = Float.infinity
            for t in minTau..<maxTau where cmnd[t] < minValue {
                minValue = cmnd[t]
                bestTau = t
            }
            if !minValue.isFinite || minValue > 0.6 { return nil }
        }

        let clarity = 1 - Double(cmnd[bestTau])
        let interpolated = parabolic(bestTau, maxTau)
        return (sampleRate / interpolated, clarity)
    }

    private func parabolic(_ tau: Int, _ maxTau: Int) -> Double {
        if tau <= 0 || tau >= maxTau - 1 { return Double(tau) }
        let s0 = Double(cmnd[tau - 1]), s1 = Double(cmnd[tau]), s2 = Double(cmnd[tau + 1])
        let denom = 2 * (2 * s1 - s2 - s0)
        if denom == 0 { return Double(tau) }
        return Double(tau) + (s2 - s0) / denom
    }

    public static func rms(_ buf: [Float]) -> Double {
        guard !buf.isEmpty else { return 0 }
        var r: Float = 0
        vDSP_rmsqv(buf, 1, &r, vDSP_Length(buf.count))
        return Double(r)
    }
}
