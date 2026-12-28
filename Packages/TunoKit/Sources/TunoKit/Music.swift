import Foundation

/// 音高换算与音名。与网页版 src/lib/music.ts 一一对应。
public enum Music {
    public static let a4Midi = 69.0
    public static let a4Freq = 440.0

    public static func midiToFreq(_ midi: Double) -> Double {
        a4Freq * pow(2, (midi - a4Midi) / 12)
    }

    public static func midiToFreq(_ midi: Int) -> Double {
        midiToFreq(Double(midi))
    }

    public static func freqToMidi(_ freq: Double) -> Double {
        a4Midi + 12 * log2(freq / a4Freq)
    }

    /// 实际频率相对目标音的音分偏差：正数偏高，负数偏低。
    public static func cents(_ freq: Double, target midi: Int) -> Double {
        guard freq.isFinite, freq > 0 else { return 0 }
        return 1200 * log2(freq / midiToFreq(midi))
    }

    private static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    private static let solfa = ["do", "升do", "re", "升re", "mi", "fa", "升fa", "sol", "升sol", "la", "升la", "si"]
    private static let naturals: Set<Int> = [0, 2, 4, 5, 7, 9, 11]

    public static func pitchClass(_ midi: Int) -> Int { ((midi % 12) + 12) % 12 }
    public static func octave(_ midi: Int) -> Int { Int((Double(midi) / 12).rounded(.down)) - 1 }
    public static func isNatural(_ midi: Int) -> Bool { naturals.contains(pitchClass(midi)) }
    public static func isBlackKey(_ midi: Int) -> Bool { !isNatural(midi) }

    /// 例如 "C♯3"
    public static func noteName(_ midi: Int) -> String { names[pitchClass(midi)] + String(octave(midi)) }
    /// 例如 "la"
    public static func solfege(_ midi: Int) -> String { solfa[pitchClass(midi)] }
    /// 例如 "A3 · la"
    public static func noteLabel(_ midi: Int) -> String { "\(noteName(midi)) · \(solfege(midi))" }

    /// 半音数 → 乐理音程名。网页版把半音数直接写成「N 度」，这里改正。
    public static func intervalName(_ semitones: Int) -> String {
        switch abs(semitones) {
        case 0: return "同度"
        case 1: return "小二度"
        case 2: return "大二度"
        case 3: return "小三度"
        case 4: return "大三度"
        case 5: return "纯四度"
        case 6: return "增四度"
        case 7: return "纯五度"
        case 8: return "小六度"
        case 9: return "大六度"
        case 10: return "小七度"
        case 11: return "大七度"
        case 12: return "纯八度"
        default: return "\(abs(semitones)) 个半音"
        }
    }
}

public enum Stats {
    public static func mean(_ xs: [Double]) -> Double {
        xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count)
    }

    public static func stdev(_ xs: [Double]) -> Double {
        guard xs.count >= 2 else { return 0 }
        let m = mean(xs)
        return sqrt(mean(xs.map { ($0 - m) * ($0 - m) }))
    }

    /// 与 JavaScript Math.round 完全一致（.5 一律向正无穷取整），保证与网页版分数一致。
    public static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
}

extension Comparable {
    public func clamped(_ lo: Self, _ hi: Self) -> Self { min(hi, max(lo, self)) }
}

/// 本地日历日 "yyyy-MM-dd"，与网页版 dayKey 一致。
public enum DayKey {
    public static func string(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func daysAgo(_ n: Int, from date: Date, calendar: Calendar = .current) -> String {
        string(calendar.date(byAdding: .day, value: -n, to: date) ?? date, calendar: calendar)
    }

    public static func string(ms: Double, calendar: Calendar = .current) -> String {
        string(Date(timeIntervalSince1970: ms / 1000), calendar: calendar)
    }
}
