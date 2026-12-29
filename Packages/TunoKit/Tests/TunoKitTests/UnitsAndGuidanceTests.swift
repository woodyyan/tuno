import XCTest
@testable import TunoKit

final class UnitsAndGuidanceTests: XCTestCase {
    func testKeysAmount() {
        XCTAssertNil(Keys.amount(12))
        XCTAssertEqual(Keys.amount(-30), "¼ 个键")
        XCTAssertEqual(Keys.amount(44), "半个键")
        XCTAssertEqual(Keys.amount(80), "¾ 个键")
        XCTAssertEqual(Keys.amount(109), "1 个键")
        XCTAssertEqual(Keys.amount(150), "1 个半键")
        XCTAssertEqual(Keys.amount(210), "2 个键")
    }

    func testKeysPhrases() {
        XCTAssertEqual(Keys.average(5), "平均几乎没差")
        XCTAssertEqual(Keys.average(30), "平均差约 ¼ 个键")
        XCTAssertEqual(Keys.average(44), "平均差约半个键")
        XCTAssertEqual(Keys.average(109), "平均差约 1 个键")
        XCTAssertEqual(Keys.signed(8), "准")
        XCTAssertEqual(Keys.signed(-22), "低一点")
        XCTAssertEqual(Keys.signed(55), "高半个键")
        XCTAssertEqual(Keys.signed(-109), "低 1 个键")
        XCTAssertEqual(Keys.bubble(3), "准")
        XCTAssertEqual(Keys.bubble(30), "↑ 偏高")
        XCTAssertEqual(Keys.bubble(-30), "↓ 偏低")
        XCTAssertEqual(Keys.short(5), "≈0")
        XCTAssertEqual(Keys.short(24), "¼")
        XCTAssertEqual(Keys.short(150), "1.5")
        XCTAssertEqual(Keys.interval(semitones: 7, direction: 1), "往上跳 7 个琴键")
    }

    func testDisplayLabels() {
        let r = Round(stage: .interval, label: "上行纯五度", hint: "", bpm: 88,
                      notes: [Note(midi: 60, start: 0, dur: 1), Note(midi: 67, start: 1.4, dur: 1)])
        XCTAssertEqual(DisplayLabel.round(r, pro: false), "往上跳 7 个琴键")
        XCTAssertEqual(DisplayLabel.round(r, pro: true), "上行纯五度")
        var d = r
        d.label = "加练 · 下行纯四度"
        d.notes = [Note(midi: 65, start: 0, dur: 1), Note(midi: 60, start: 1.4, dur: 1)]
        XCTAssertEqual(DisplayLabel.round(d, pro: false), "加练 · 往下跳 5 个琴键")
        let rec = SessionRecord(ts: 0, stage: .interval, score: 80, meanAbsCents: 20, hitRate: 0.8, label: "上行 5 度",
                                intervals: [IntervalStat(semitones: 5, direction: 1, meanCents: 3)])
        XCTAssertEqual(DisplayLabel.record(rec, pro: false), "往上跳 5 个琴键")
        let long = Round(stage: .longtone, label: "长音 A3 · la", hint: "", bpm: 60, notes: [Note(midi: 57, start: 0, dur: 3)])
        XCTAssertEqual(DisplayLabel.round(long, pro: false), "长音 A3 · la")
    }

    func nr(_ midi: Int, _ cents: Double, frames: Int = 10) -> NoteResult {
        NoteResult(midi: midi, meanCents: cents, meanAbsCents: abs(cents), onsetCents: 0, hitRate: 0.8, std: 5,
                   frames: frames, missed: frames == 0)
    }

    func testResultTip() {
        XCTAssertEqual(Feedback.resultTip([nr(62, 8), nr(69, -55)], tolerance: 40, pro: false), "第 2 个音 A4 唱低了半个键，下次往上提一点")
        XCTAssertEqual(Feedback.resultTip([nr(62, 8), nr(69, -55)], tolerance: 40, pro: true), "第 2 个音 A4 唱低了55¢，下次往上提一点")
        XCTAssertEqual(Feedback.resultTip([nr(57, 110)], tolerance: 40, pro: false), "这个音唱高了 1 个键，下次往下收一点")
        XCTAssertEqual(Feedback.resultTip([nr(62, 8), nr(69, -20)], tolerance: 40, pro: false), "每个音都在合格区里，保持这个感觉")
        XCTAssertEqual(Feedback.resultTip([nr(62, 8), nr(69, 0, frames: 0)], tolerance: 40, pro: false), "第 2 个音 A4 没唱出来，下次大胆开口")
        // 短音只有 1–2 帧但唱到了（missed=false），不提示没唱出
        XCTAssertNotEqual(Feedback.resultTip([nr(62, 8), nr(69, 5, frames: 2)], tolerance: 40, pro: false),
                          "第 2 个音 A4 没唱出来，下次大胆开口")
        XCTAssertEqual(Feedback.hitTone(0.9), .good)
        XCTAssertEqual(Feedback.hitTone(0.6), .ok)
    }

    func testWeakSpotPlainText() {
        let w = WeakSpot(semitones: 5, direction: -1, cents: -26)
        XCTAssertEqual(w.describe(pro: false), "往下跳 5 个琴键时容易唱低（约 ¼ 个键）")
        XCTAssertEqual(w.describe(pro: true), "下行纯四度容易唱低约 26¢")
    }

    func result(_ stage: StageID, _ score: Int) -> RoundResult {
        RoundResult(stage: stage, label: "t", score: score, meanAbsCents: 20, hitRate: 0.8, noteResults: [],
                    intervals: [], heard: true, passed: score >= 70)
    }

    /// 第一次打开：引导从听辨开始，长音保持开放
    func testGuidanceStartsAtDiscrimination() {
        var p = PracticeProgress.initial
        XCTAssertEqual(p.stage, .discriminate)
        XCTAssertEqual(p.recommendedStage, .discriminate)
        XCTAssertTrue(p.unlocked.contains(.longtone))
        XCTAssertFalse(p.isPassed(.longtone))

        for s in [80, 80, 80, 80] { p = p.applying(result(.discriminate, s)).progress }
        XCTAssertTrue(p.isPassed(.discriminate))
        XCTAssertEqual(p.recommendedStage, .longtone)

        for s in [80, 80, 80, 80] { p = p.applying(result(.longtone, s)).progress }
        XCTAssertTrue(p.unlocked.contains(.interval))
        XCTAssertEqual(p.recommendedStage, .interval)
    }

    /// 只练过长音、没练听辨：仍然先引导去听辨
    func testGuidanceStaysOnFirstUnpassed() {
        var p = PracticeProgress.initial
        for s in [90, 90, 90, 90] { p = p.applying(result(.longtone, s)).progress }
        XCTAssertEqual(p.recommendedStage, .discriminate)
    }
}
