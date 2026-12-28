import XCTest
@testable import TunoKit

/// 固定种子的随机数，保证出题测试可复现
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// 与网页版 scripts/verify.ts 同一组用例（麦克风文案相关用例是 Safari 专用，原生端不需要）。
final class VerifyParityTests: XCTestCase {
    let sr = 24000.0
    let n = 2048

    func sine(_ freq: Double, amp: Double = 0.5) -> [Float] {
        (0..<n).map { Float(amp * sin(2 * .pi * freq * Double($0) / sr)) }
    }

    func testYinAccuracy() {
        let yin = YinDetector(sampleRate: sr)
        for (name, freq, midi) in [("A4", 440.0, 69), ("C4", 261.63, 60), ("C3", 130.81, 48), ("E4", 329.63, 64)] {
            guard let r = yin.detect(sine(freq)) else { return XCTFail("\(name) null") }
            XCTAssertLessThan(abs(r.freq - freq), 2.5, name)
            XCTAssertLessThan(abs(Music.cents(r.freq, target: midi)), 8, name)
        }
    }

    func testYinFlat100Cents() {
        let r = YinDetector(sampleRate: sr).detect(sine(415.3))!
        XCTAssertLessThan(abs(Music.cents(r.freq, target: 69) + 100), 10)
    }

    func testYinQuietSignalStillDetects() {
        let r = YinDetector(sampleRate: sr).detect(sine(440, amp: 0.0005))
        XCTAssertNotNil(r)
        XCTAssertLessThan(abs(r!.freq - 440), 2)
    }

    let notes = [Note(midi: 60, start: 0, dur: 1), Note(midi: 64, start: 1.3, dur: 1.6)]
    let bpm = 88.0
    var spb: Double { 60 / bpm }

    func samples(_ offsetCents: Double) -> [Sample] {
        var out: [Sample] = []
        for note in notes {
            var t = note.start * spb
            while t < (note.start + note.dur) * spb {
                out.append(Sample(t: t, freq: Music.midiToFreq(note.midi) * pow(2, offsetCents / 1200), rms: 0.2))
                t += 0.06
            }
        }
        return out
    }

    func score(_ s: [Sample], _ ns: [Note]? = nil, stage: StageID = .interval) -> RoundResult {
        Scoring.scoreRound(stage: stage, label: "test", notes: ns ?? notes, samples: s, bpm: bpm, tolerance: 40)
    }

    func testPerfectNearFull() { XCTAssertGreaterThanOrEqual(score(samples(0)).score, 95) }

    func testOff30StillHit() {
        let r = score(samples(30))
        XCTAssertGreaterThanOrEqual(r.score, 70)
        XCTAssertGreaterThan(r.hitRate, 0.9)
    }

    func testOff90Fails() {
        let r = score(samples(90))
        XCTAssertLessThan(r.score, 70)
        XCTAssertEqual(r.hitRate, 0)
    }

    func testSilentZero() {
        let r = score([])
        XCTAssertEqual(r.score, 0)
        XCTAssertFalse(r.heard)
    }

    func testEarlyOnsetNoCrosstalk() {
        var s: [Sample] = []
        var t = 0.0
        while t < notes[0].dur * spb { s.append(Sample(t: t, freq: Music.midiToFreq(60), rms: 0.2)); t += 0.06 }
        t = notes[0].dur * spb - 0.12
        while t < 2.4 { s.append(Sample(t: t, freq: Music.midiToFreq(64), rms: 0.2)); t += 0.06 }
        let r = score(s)
        XCTAssertLessThan(r.noteResults[0].meanAbsCents, 20)
        XCTAssertLessThan(r.noteResults[1].meanAbsCents, 20)
    }

    func testShakyLongTonePenalized() {
        var s: [Sample] = []
        var t = 0.0
        while t < notes[0].dur * spb {
            let c = t.truncatingRemainder(dividingBy: 0.24) < 0.12 ? 55.0 : -55.0
            s.append(Sample(t: t, freq: Music.midiToFreq(60) * pow(2, c / 1200), rms: 0.2))
            t += 0.06
        }
        XCTAssertLessThan(score(s, [notes[0]], stage: .longtone).score, 60)
    }

    func testGeneratedRoundsAreValid() {
        var rng = SeededRNG(42)
        let range = PitchRange(low: 50, high: 70)
        for stage in [StageID.longtone, .interval, .phrase, .challenge, .discriminate] {
            for i in 0..<40 {
                let r = Curriculum.generateRound(stage, difficulty: 1 + i % 10, range: range, using: &rng)
                XCTAssertFalse(r.notes.isEmpty)
                XCTAssertTrue(r.notes.allSatisfy { $0.midi >= 30 && $0.midi <= 95 }, "\(stage) \(r.notes)")
            }
        }
    }

    func testLongToneRandomAndNatural() {
        var rng = SeededRNG(7)
        let range = PitchRange(low: 50, high: 70)
        let midis = Set((0..<40).map { _ in Curriculum.generateRound(.longtone, difficulty: 3, range: range, using: &rng).notes[0].midi })
        XCTAssertGreaterThanOrEqual(midis.count, 5)
        XCTAssertTrue(midis.allSatisfy(Music.isNatural))
    }

    func simulate(delay: Double, attackCents: Double, attackSec: Double, jitter: Double) -> RoundResult {
        let simBpm = 88.0, sp = 60 / 88.0
        var s: [Sample] = []
        var t = delay
        while t <= 2.9 * sp {
            let local = t - delay
            if let nn = notes.first(where: { local >= $0.start * sp && local <= ($0.start + $0.dur) * sp }) {
                let since = local - nn.start * sp
                var c = 0.0
                if since < attackSec { c = attackCents * (1 - since / attackSec) }
                c += sin(since * 17) * jitter
                s.append(Sample(t: t, freq: Music.midiToFreq(nn.midi) * pow(2, c / 1200), rms: 0.2))
            }
            t += 0.06
        }
        return Scoring.scoreRound(stage: .interval, label: "sim", notes: notes, samples: s, bpm: simBpm, tolerance: 40)
    }

    func testLateStartDoesNotRuinFirstNote() {
        let r = simulate(delay: 0.32, attackCents: -180, attackSec: 0.15, jitter: 4)
        let n0 = r.noteResults[0], n1 = r.noteResults[1]
        XCTAssertGreaterThan(n0.hitRate, 0.85)
        XCTAssertLessThan(n0.meanAbsCents, 25)
        XCTAssertLessThan(abs(n0.meanAbsCents - n1.meanAbsCents), 15)
        XCTAssertLessThan(abs(n0.hitRate - n1.hitRate), 0.15)
    }

    func testSporadicMisdetectionTolerated() {
        var s: [Sample] = []
        for note in notes {
            var k = 0
            var t = note.start * spb
            while t < (note.start + note.dur) * spb {
                s.append(Sample(t: t, freq: Music.midiToFreq(note.midi) * (k % 6 == 0 ? 2.1 : 1), rms: 0.2))
                k += 1
                t += 0.06
            }
        }
        XCTAssertTrue(score(s).noteResults.allSatisfy { $0.meanAbsCents < 30 && $0.hitRate > 0.7 })
    }

    func testBadAttackStillPenalized() {
        let r = simulate(delay: 0.2, attackCents: -350, attackSec: 0.3, jitter: 4)
        XCTAssertTrue(r.noteResults[0].meanAbsCents > 30 || r.noteResults[0].hitRate < 0.8)
    }

    func testPhraseTransposedIntoRange() {
        var rng = SeededRNG(3)
        let range = PitchRange(low: 50, high: 70)
        for _ in 0..<30 {
            let r = Curriculum.generateRound(.phrase, difficulty: 5, range: range, using: &rng)
            XCTAssertTrue(r.notes.allSatisfy { $0.midi >= range.low - 3 && $0.midi <= range.high + 3 }, "\(r.label)")
        }
    }

    // MARK: Trend

    let now = Date()
    func rec(_ score: Int, _ ts: Date) -> SessionRecord {
        SessionRecord(ts: ts.timeIntervalSince1970 * 1000, stage: .longtone, score: score, meanAbsCents: 30, hitRate: 0.7, label: "t")
    }

    func testTrendSameDayFallsBackToRounds() {
        let h = [72, 78, 81, 85].enumerated().map { i, s in rec(s, now.addingTimeInterval(Double(-(4 - i) * 60))) }
        let t = TrendBuilder.build(h, now: now)
        XCTAssertEqual(t.unit, .round)
        XCTAssertEqual(t.points.count, 4)
        XCTAssertEqual(t.best, 85)
    }

    func testTrendSinglePoint() {
        let t = TrendBuilder.build([rec(76, now)], now: now)
        XCTAssertEqual(t.unit, .round)
        XCTAssertEqual(t.points.first?.value, 76)
    }

    func testTrendAcrossDays() {
        let cal = Calendar.current
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: now)!
        let h = [rec(60, cal.date(byAdding: .day, value: -3, to: noon)!), rec(70, cal.date(byAdding: .day, value: -1, to: noon)!), rec(80, noon)]
        let t = TrendBuilder.build(h, now: noon)
        XCTAssertEqual(t.unit, .day)
        XCTAssertEqual(t.dayCount, 3)
    }

    func testTrendEmptyAndCap() {
        XCTAssertEqual(TrendBuilder.build([], now: now).unit, .empty)
        let many = (0..<40).map { rec(50 + $0 % 20, now.addingTimeInterval(Double(-(40 - $0) * 60))) }
        XCTAssertEqual(TrendBuilder.build(many, now: now).points.count, 14)
    }

    // MARK: Stable window & trail

    func testStableWindows() {
        let w = Scoring.stableWindow(Note(midi: 60, start: 0, dur: 3), bpm: 60)
        XCTAssertEqual(w.start, 0.1, accuracy: 1e-9)
        XCTAssertEqual(w.end, 2.94, accuracy: 1e-9)
        let s = Scoring.stableWindow(Note(midi: 60, start: 1, dur: 0.5), bpm: 108)
        XCTAssertGreaterThan(s.end - s.start, 0.1)
        let tiny = Scoring.stableWindow(Note(midi: 60, start: 0, dur: 0.1), bpm: 120)
        XCTAssertGreaterThanOrEqual(tiny.end, tiny.start)
    }

    func testTrailSegments() {
        XCTAssertEqual(Trail.build([0, 5, 8, .nan, 10, 12, .nan, 6], width: 320, height: 74).segments.count, 3)
        let solid = Trail.build([0, 5, 10, 4], width: 320, height: 74)
        XCTAssertEqual(solid.segments.count, 1)
        XCTAssertEqual(solid.segments[0].count, 4)
        let gap = Trail.build([.nan, .nan, .nan], width: 320, height: 74)
        XCTAssertTrue(gap.segments.isEmpty)
        XCTAssertNil(gap.last)
        let wild = Trail.build([-900, 0, 900], width: 320, height: 74)
        XCTAssertTrue(wild.segments[0].allSatisfy { $0.y >= 2 && $0.y <= 72 })
    }
}
