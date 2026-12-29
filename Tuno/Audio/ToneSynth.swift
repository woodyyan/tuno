import AVFoundation
import TunoKit
import os

/// 合成钢琴音（加法合成 + ADSR）。在实时渲染线程里运行，用 os_unfair_lock 保护音符表。
/// 基频干净、泛音少：标准音本身就是「打地基」用的，越干净越好模仿。
final class ToneSynth: @unchecked Sendable {
    private struct Voice {
        var freq: Double
        var start: Int64
        var off: Int64
        var end: Int64
        var fast = false
    }

    let sampleRate: Double
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var voices: [Voice] = []
    private var frame: Int64 = 0

    // 增益/延音按真机反馈调高：旧值 gain 0.24 × sustain 0.28，持续段峰值仅约
    // -25 dBFS，扬声器上经常听不清。现持续段约 -12 dBFS、起音峰值约 -7 dBFS，
    // 多音叠加由 render 里的 tanh 软限幅兜底，不削波破音。
    private let gain = 0.60
    private let attack = 0.008
    private let decayTau = 0.20
    private let sustain = 0.50
    private let releaseSec = 1.2

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        voices.reserveCapacity(64)
    }

    deinit {
        lock.deinitialize(count: 1)
        lock.deallocate()
    }

    func schedule(_ notes: [Note], bpm: Double, leadIn: Double = 0.1) {
        let spb = 60 / bpm
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        let base = frame + Int64(leadIn * sampleRate)
        for n in notes {
            let s = base + Int64(n.start * spb * sampleRate)
            let off = s + Int64(max(0.12, n.dur * spb * 0.92) * sampleRate)
            voices.append(Voice(freq: Music.midiToFreq(n.midi), start: s, off: off, end: off + Int64(releaseSec * sampleRate)))
        }
    }

    func stopAll() {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        voices.removeAll { $0.start >= frame }
        let fadeEnd = frame + Int64(0.06 * sampleRate)
        for i in voices.indices {
            voices[i].off = min(voices[i].off, frame)
            voices[i].end = min(voices[i].end, fadeEnd)
            voices[i].fast = true
        }
    }

    private func held(_ t: Double) -> Double {
        t < attack ? t / attack : sustain + (1 - sustain) * exp(-(t - attack) / decayTau)
    }

    private func level(_ v: Voice, at f: Int64) -> Double {
        let t = Double(f - v.start) / sampleRate
        if f < v.off { return held(t) }
        let tOff = Double(v.off - v.start) / sampleRate
        let since = Double(f - v.off) / sampleRate
        return held(tOff) * exp(-since / (v.fast ? 0.012 : releaseSec / 5))
    }

    private func wave(_ freq: Double, _ t: Double) -> Double {
        let p = 2 * Double.pi * freq * t
        return (sin(p) + 0.42 * sin(2 * p) + 0.2 * sin(3 * p) * exp(-t * 3) + 0.08 * sin(4 * p) * exp(-t * 5)) / 1.5
    }

    fileprivate func render(frameCount: Int, into buffers: UnsafeMutableAudioBufferListPointer) {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        for i in 0..<frameCount {
            let f = frame + Int64(i)
            var s = 0.0
            for v in voices where f >= v.start && f < v.end {
                s += level(v, at: f) * wave(v.freq, Double(f - v.start) / sampleRate)
            }
            let out = Float(tanh(s * gain)) // 软限幅：单音近乎无损，多音叠加不破音
            for b in buffers {
                b.mData?.assumingMemoryBound(to: Float.self)[i] = out
            }
        }
        frame += Int64(frameCount)
        voices.removeAll { $0.end <= frame }
    }

    static func renderBlock(_ synth: ToneSynth) -> AVAudioSourceNodeRenderBlock {
        { _, _, frameCount, bufferList in
            synth.render(frameCount: Int(frameCount), into: UnsafeMutableAudioBufferListPointer(bufferList))
            return noErr
        }
    }
}
