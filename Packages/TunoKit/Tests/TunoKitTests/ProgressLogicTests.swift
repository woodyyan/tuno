import XCTest
@testable import TunoKit

/// iOS 端新增 / 原生化的逻辑
final class ProgressLogicTests: XCTestCase {
    let cal = Calendar.current
    lazy var day1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!

    func result(_ stage: StageID, _ score: Int) -> RoundResult {
        RoundResult(stage: stage, label: "t", score: score, meanAbsCents: 20, hitRate: 0.8, noteResults: [],
                    intervals: [], heard: true, passed: score >= 70)
    }

    func testUnlockAfterFourWithAverage72() {
        var p = PracticeProgress.initial
        var unlockedNow: [StageID] = []
        for s in [60, 75, 75, 75] {
            let r = p.applying(result(.longtone, s), now: day1)
            p = r.progress
            unlockedNow = r.newlyUnlocked
        }
        XCTAssertEqual(unlockedNow, [.interval])
        XCTAssertTrue(p.unlocked.contains(.interval))
        XCTAssertNil(p.unlockHint(after: .longtone))
    }

    func testNoUnlockWhenAverageLow() {
        var p = PracticeProgress.initial
        for s in [80, 70, 70, 70] { p = p.applying(result(.longtone, s), now: day1).progress }
        XCTAssertFalse(p.unlocked.contains(.interval))
        let hint = p.unlockHint(after: .longtone)!
        XCTAssertEqual(hint.text, "近 3 次平均再提 2 分")
    }

    func testAdaptiveDifficulty() {
        var p = PracticeProgress.initial
        p = p.applying(result(.longtone, 90), now: day1).progress
        p = p.applying(result(.longtone, 90), now: day1).progress
        XCTAssertEqual(p.difficulty, 4)
        p = p.applying(result(.longtone, 50), now: day1).progress
        p = p.applying(result(.longtone, 50), now: day1).progress
        XCTAssertEqual(p.difficulty, 3)
        XCTAssertEqual(Curriculum.tolerance(for: 1), 62)
        XCTAssertEqual(Curriculum.tolerance(for: 10), 28)
    }

    func testStreakAndTodayCount() {
        var p = PracticeProgress.initial
        p = p.applying(result(.longtone, 80), now: day1).progress
        p = p.applying(result(.longtone, 80), now: day1).progress
        XCTAssertEqual(p.streak, 1)
        XCTAssertEqual(p.todayCount(now: day1), 2)
        let day2 = cal.date(byAdding: .day, value: 1, to: day1)!
        p = p.applying(result(.longtone, 80), now: day2).progress
        XCTAssertEqual(p.streak, 2)
        XCTAssertEqual(p.todayCount(now: day2), 1)
        let day5 = cal.date(byAdding: .day, value: 4, to: day1)!
        XCTAssertEqual(p.currentStreak(now: day5), 0)
        XCTAssertEqual(p.todayCount(now: day5), 0)
        p = p.applying(result(.longtone, 80), now: day5).progress
        XCTAssertEqual(p.streak, 1)
    }

    func testWeakSpot() {
        var p = PracticeProgress.initial
        for _ in 0..<4 {
            var r = result(.interval, 70)
            r.intervals = [IntervalStat(semitones: 5, direction: -1, meanCents: -26), IntervalStat(semitones: 7, direction: 1, meanCents: 5)]
            p = p.applying(r, now: day1).progress
        }
        let w = p.weakSpot!
        XCTAssertEqual(w.semitones, 5)
        XCTAssertEqual(w.direction, -1)
        XCTAssertEqual(w.text, "下行纯四度容易唱低约 26¢")
    }

    func testIntervalDrillHitsRequestedInterval() {
        var rng = SeededRNG(9)
        let range = PitchRange(low: 50, high: 66)
        for dir in [1, -1] {
            for _ in 0..<20 {
                let r = Curriculum.intervalDrill(semitones: 5, direction: dir, range: range, using: &rng)
                XCTAssertEqual(r.notes[1].midi - r.notes[0].midi, 5 * dir)
                XCTAssertTrue(r.notes.allSatisfy { $0.midi >= range.low && $0.midi <= range.high })
            }
        }
    }

    func testCalibrationMath() {
        XCTAssertNil(CalibrationMath.median([57, 57, 57]))
        XCTAssertEqual(CalibrationMath.median([56.8, 57.1, 57.2, 56.9, 57.0, 70]), 57)
        XCTAssertEqual(CalibrationMath.range(around: 57), PitchRange(low: 49, high: 65))
        XCTAssertEqual(CalibrationMath.range(around: 40), PitchRange(low: 36, high: 48))
    }

    func testIntervalNamesFixWebLabel() {
        XCTAssertEqual(Music.intervalName(7), "纯五度")
        XCTAssertEqual(Music.noteLabel(57), "A3 · la")
        XCTAssertEqual(Music.noteName(61), "C♯4")
    }

    /// 网页版 localStorage 导出的 JSON 能直接读进来
    func testDecodesWebExport() throws {
        let json = """
        {"version":1,"stage":"interval","difficulty":4,"range":{"low":49,"high":65},
         "history":[{"ts":1766880000000,"stage":"longtone","score":84,"meanAbsCents":18,"hitRate":0.912,"label":"长音 A3 · la"},
                    {"ts":1766880060000,"stage":"interval","score":71,"meanAbsCents":31,"hitRate":0.7,"label":"上行 5 度",
                     "intervals":[{"semitones":5,"direction":1,"meanCents":-12}]}],
         "events":[{"ts":1766880000000,"type":"stage_pick","payload":{"stage":"interval","n":3,"ok":true}}],
         "hitStreak":0,"missStreak":0,"lastDay":"2026-12-28","streak":12,"todayCount":2,"todayDay":"2026-12-28",
         "unlocked":["calibrate","discriminate","longtone","interval"]}
        """
        let p = try JSONDecoder().decode(PracticeProgress.self, from: Data(json.utf8))
        XCTAssertEqual(p.stage, .interval)
        XCTAssertEqual(p.range, PitchRange(low: 49, high: 65))
        XCTAssertEqual(p.history.count, 2)
        XCTAssertEqual(p.events.first?.payload["ok"], .bool(true))
        // 再编码再解码不丢字段
        let again = try JSONDecoder().decode(PracticeProgress.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(again, p)
    }

    func testDecodesPartialJSONWithDefaults() throws {
        let p = try JSONDecoder().decode(PracticeProgress.self, from: Data(#"{"streak":3}"#.utf8))
        XCTAssertEqual(p.streak, 3)
        XCTAssertEqual(p.unlocked, PracticeProgress.initial.unlocked)
        XCTAssertNil(p.range)
    }

    /// 端到端：48 kHz 正弦 → PitchStream → 帧时间与音高都对
    func testPitchStreamFramesAt48k() {
        let sr = 48000.0
        let stream = PitchStream(sampleRate: sr, hopSeconds: 0.03)
        let freq = Music.midiToFreq(57)
        let total = Int(sr * 0.5)
        let samples = (0..<total).map { Float(0.3 * sin(2 * .pi * freq * Double($0) / sr)) }
        var frames: [PitchFrame] = []
        // 模拟 iOS 分块回调：每块 1024
        var i = 0
        while i < total {
            let chunk = Array(samples[i..<min(total, i + 1024)])
            frames += stream.process(chunk, startTime: 10 + Double(i) / sr)
            i += 1024
        }
        XCTAssertGreaterThanOrEqual(frames.count, 12)
        let voiced = frames.compactMap(\.freq)
        XCTAssertEqual(voiced.count, frames.count)
        XCTAssertTrue(voiced.allSatisfy { abs(Music.cents($0, target: 57)) < 5 })
        let gaps = zip(frames.dropFirst(), frames).map { $0.t - $1.t }
        XCTAssertTrue(gaps.allSatisfy { abs($0 - 0.03) < 1e-6 })
        // 静音灌满一个窗口后不再出音高
        XCTAssertNil(stream.process([Float](repeating: 0, count: 8192), startTime: 11).last?.freq)
    }

    func testTrailDownsample() {
        let trail = (0..<600).map { $0 == 300 ? TrailSample.gap : TrailSample(cents: Double($0 % 50)) }
        let d = Trail.downsample(trail)
        XCTAssertLessThanOrEqual(d.count, 240)
        // 窗口内有稳定点时优先保留，不再因单个断点整段消失
        XCTAssertEqual(d.filter(\.isGap).count, 0)
        let allGap = Trail.downsample([TrailSample](repeating: .gap, count: 600))
        XCTAssertTrue(allGap.allSatisfy(\.isGap))
    }

    /// 慢速成绩记入历史（label 带速度）但不计难度晋升与解锁；1× 才计
    func testSlowPracticeDoesNotAdvance() {
        func slow(_ stage: StageID, _ score: Int, speed: Double = 0.5) -> RoundResult {
            RoundResult(stage: stage, label: "茉莉花 · 完整乐句 · \(Round.speedText(speed))", score: score,
                        meanAbsCents: 10, hitRate: 0.9, noteResults: [], intervals: [],
                        heard: true, passed: score >= 70, speed: speed)
        }
        var p = PracticeProgress.initial
        let difficultyBefore = p.difficulty
        // 慢速连唱 4 次高分：难度不动、不解锁、今日关数照常累计
        for _ in 0..<4 { p = p.applying(slow(.phrase, 95), now: day1).progress }
        XCTAssertEqual(p.difficulty, difficultyBefore)
        XCTAssertFalse(p.unlocked.contains(.challenge))
        XCTAssertFalse(p.isPassed(.phrase))
        XCTAssertNil(p.recentAverage(of: .phrase))
        XCTAssertEqual(p.todayCount(now: day1), 4)
        XCTAssertEqual(p.history.last?.speed, 0.5)
        XCTAssertEqual(p.history.last?.label, "茉莉花 · 完整乐句 · 0.5×")
        XCTAssertFalse(p.history.last!.countsForProgress)
        // 慢速低分也不拉低难度
        for _ in 0..<2 { p = p.applying(slow(.phrase, 40, speed: 0.75), now: day1).progress }
        XCTAssertEqual(p.difficulty, difficultyBefore)
        // 改唱 1× 四次达标：正常解锁
        for s in [80, 80, 80, 80] { p = p.applying(result(.phrase, s), now: day1).progress }
        XCTAssertTrue(p.unlocked.contains(.challenge))
        XCTAssertTrue(p.isPassed(.phrase))
        XCTAssertNil(p.history.last?.speed)
    }
}
