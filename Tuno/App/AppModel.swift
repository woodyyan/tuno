import SwiftUI
import TunoKit

enum SettingsKey {
    static let onboarded = "onboarded"
    static let haptics = "hapticsOn"
    static let beatHaptics = "beatHapticsOn"
    static let headphone = "headphoneReminder"
    static let reminderOn = "reminderOn"
    static let reminderMinutes = "reminderMinutes"
    static let dailyGoal = "dailyGoal"
    static let proUnits = "proUnits"
}

/// 一次全屏练习的入口参数
struct PracticeRequest: Identifiable, Equatable {
    let id = UUID()
    let stage: StageID
    var drill: WeakSpot?
}

extension StageID: @retroactive Identifiable {
    public var id: String { rawValue }
}

/// 全局状态：练习进度（与网页版 JSON 兼容）+ 本机设置 + 导航意图。
@MainActor
@Observable
final class AppModel {
    private(set) var progress: PracticeProgress
    let pitch = PitchEngine()

    /// 当前全屏练习（fullScreenCover）
    var activePractice: PracticeRequest?
    /// 解锁庆祝 Sheet
    var unlockSheet: StageID?
    @ObservationIgnored private var pendingUnlock: StageID?
    /// 庆祝 Sheet 里点了「现在试一句」，等 Sheet 收起后再开练
    @ObservationIgnored var queuedStage: StageID?

    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: SettingsKey.onboarded) } }
    var hapticsOn: Bool { didSet { defaults.set(hapticsOn, forKey: SettingsKey.haptics) } }
    /// 唱旋律时每拍轻震（默认开；只震不发声）
    var beatHapticsOn: Bool { didSet { defaults.set(beatHapticsOn, forKey: SettingsKey.beatHaptics) } }
    var headphoneReminder: Bool { didSet { defaults.set(headphoneReminder, forKey: SettingsKey.headphone) } }
    private(set) var reminderOn: Bool { didSet { defaults.set(reminderOn, forKey: SettingsKey.reminderOn) } }
    private(set) var reminderMinutes: Int { didSet { defaults.set(reminderMinutes, forKey: SettingsKey.reminderMinutes) } }
    var dailyGoal: Int { didSet { defaults.set(dailyGoal, forKey: SettingsKey.dailyGoal) } }
    /// 显示专业单位（音分）；默认关，用「琴键」
    var proUnits: Bool { didSet { defaults.set(proUnits, forKey: SettingsKey.proUnits) } }

    @ObservationIgnored private let store = ProgressStore()
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: [
            SettingsKey.haptics: true,
            SettingsKey.beatHaptics: true,
            SettingsKey.headphone: true,
            SettingsKey.reminderOn: false,
            SettingsKey.reminderMinutes: 20 * 60,
            SettingsKey.dailyGoal: 3,
            SettingsKey.proUnits: false,
        ])
        progress = store.load()
        onboarded = defaults.bool(forKey: SettingsKey.onboarded)
        hapticsOn = defaults.bool(forKey: SettingsKey.haptics)
        beatHapticsOn = defaults.bool(forKey: SettingsKey.beatHaptics)
        headphoneReminder = defaults.bool(forKey: SettingsKey.headphone)
        reminderOn = defaults.bool(forKey: SettingsKey.reminderOn)
        reminderMinutes = defaults.integer(forKey: SettingsKey.reminderMinutes)
        dailyGoal = max(1, defaults.integer(forKey: SettingsKey.dailyGoal))
        proUnits = defaults.bool(forKey: SettingsKey.proUnits)
    }

    // MARK: 派生数据

    var range: PitchRange { progress.range ?? Curriculum.defaultRange }
    var todayCount: Int { progress.todayCount() }
    var streak: Int { progress.currentStreak() }

    func isUnlocked(_ stage: StageID) -> Bool { progress.unlocked.contains(stage) }

    /// 首页「继续」要练的关：路径上第一个已解锁、还没过关的阶段（第一次打开 = 听辨训练）
    var continueStage: StageID { progress.recommendedStage }

    // MARK: 练习

    func start(_ stage: StageID) {
        guard isUnlocked(stage) else { return }
        progress.stage = stage
        progress.track("stage_pick", ["stage": .string(stage.rawValue)])
        save()
        activePractice = PracticeRequest(stage: stage)
    }

    func startDrill(_ spot: WeakSpot) {
        progress.track("drill_start", ["semitones": .number(Double(spot.semitones)), "direction": .number(Double(spot.direction))])
        save()
        activePractice = PracticeRequest(stage: .interval, drill: spot)
    }

    /// 记录一关结果；新解锁的阶段在练习页收起后弹庆祝 Sheet
    func record(_ result: RoundResult) {
        let (next, newly) = progress.applying(result)
        progress = next
        save()
        if let s = newly.last { pendingUnlock = s }
    }

    func practiceDismissed() {
        if let s = pendingUnlock {
            pendingUnlock = nil
            unlockSheet = s
        }
    }

    func unlockSheetDismissed() {
        if let s = queuedStage {
            queuedStage = nil
            start(s)
        }
    }

    func setRange(_ range: PitchRange, median: Int) {
        progress.range = range
        progress.track("calibrated", ["median": .number(Double(median)), "low": .number(Double(range.low)), "high": .number(Double(range.high))])
        save()
    }

    func resetAll() {
        progress = .initial
        save()
    }

    func exportFile() throws -> URL { try store.export(progress) }

    // MARK: 提醒

    /// 打开 / 关闭每日提醒；系统拒绝通知权限时返回 false
    func setReminder(_ on: Bool) async -> Bool {
        if on {
            guard await ReminderScheduler.requestAuthorization() else {
                reminderOn = false
                return false
            }
            ReminderScheduler.schedule(minutes: reminderMinutes, goal: dailyGoal)
        } else {
            ReminderScheduler.cancel()
        }
        reminderOn = on
        return true
    }

    func setReminderTime(_ minutes: Int) {
        reminderMinutes = minutes
        if reminderOn { ReminderScheduler.schedule(minutes: minutes, goal: dailyGoal) }
    }

    private func save() { store.save(progress) }
}

/// 进度存成一个 JSON 文件（Application Support/Tuno/progress.json），格式与网页版导出一致。
struct ProgressStore {
    let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Tuno", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appending(path: "progress.json")
    }

    func load() -> PracticeProgress {
        guard let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode(PracticeProgress.self, from: data) else { return .initial }
        return p
    }

    func save(_ p: PracticeProgress) {
        guard let data = try? JSONEncoder().encode(p) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    func export(_ p: PracticeProgress) throws -> URL {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let out = FileManager.default.temporaryDirectory.appending(path: "tuno-data-\(DayKey.string(Date())).json")
        try enc.encode(p).write(to: out, options: .atomic)
        return out
    }
}
