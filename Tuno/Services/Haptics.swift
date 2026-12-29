import CoreHaptics
import UIKit

/// 触感反馈（设置里可关）。
///
/// 倒数的三下改用 Core Haptics 的瞬态振动（CHHapticEngine）：
/// - UIImpactFeedbackGenerator 的首次触发要等 Taptic Engine 启动，会晚几十到上百毫秒；
///   倒数间隔只有 1 秒，第一下很容易「吞掉」或者和下一下糊在一起。
/// - Core Haptics 可以提前 prepare()，并按时间点排程（0 / 1 / 2 秒），三下的节奏是准的；
///   强度也能调，最后一下「开口」明显比前两下重。
/// 不支持 Core Haptics 的设备（如 iPad、老设备）回落到 UIKit 反馈。
@MainActor
enum Haptics {
    static var enabled: Bool { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }

    private static let engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let e = try? CHHapticEngine()
        e?.playsHapticsOnly = true   // 只震不发声，避免和录音的 playAndRecord 音频会话冲突导致引擎起不来
        e?.isAutoShutdownEnabled = false   // 频繁自动关机再启动会拖慢第一下
        e?.stoppedHandler = { _ in }
        e?.resetHandler = { [weak e] in try? e?.start() }   // 系统重置后自动重启，否则之后全部静默
        return e
    }()

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let notify = UINotificationFeedbackGenerator()
    /// 必须强引用正在播放的 player：局部变量在函数返回后释放，排程的震动会被取消（真机不震的根因）
    private static var activePlayers: [CHHapticAdvancedPatternPlayer] = []
    /// 回落排程的代次：cancelScheduled() 后，之前排的 UIKit 震动全部作废
    private static var scheduleGeneration = 0

    /// 唱的时候每拍轻震（设置里可单独关；只震不发声，避免节拍音被麦克风拾入）
    static var beatEnabled: Bool {
        enabled && (UserDefaults.standard.object(forKey: SettingsKey.beatHaptics) as? Bool ?? true)
    }

    /// 取消所有已排程但还没震的震动（离开练习 / 切速度重听时调用，免得关掉页面还在震）
    static func cancelScheduled() {
        scheduleGeneration += 1
        for p in activePlayers { try? p.stop(atTime: CHHapticTimeImmediate) }
        activePlayers.removeAll()
    }

    /// 启动引擎并预热 Taptic Engine（进入练习 / 切到「想」之前调用）
    static func prepare() {
        guard enabled else { return }
        if let e = engine { try? e.start() }
        light.prepare(); heavy.prepare(); softGen.prepare()
    }

    /// 单次瞬态振动
    static func transient(intensity: Float, sharpness: Float) {
        if let e = engine, (try? e.start()) != nil {
            let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: 0)
            if let p = try? CHHapticPattern(events: [event], parameters: []),
               let player = try? e.makeAdvancedPlayer(with: p) {
                retain(player)
                if (try? player.start(atTime: CHHapticTimeImmediate)) != nil { return }
                release(player)
            }
        }
        // 回落：UIKit
        if intensity >= 0.8 { heavy.impactOccurred(intensity: CGFloat(intensity)) }
        else { light.impactOccurred(intensity: CGFloat(max(0.5, intensity))) }
    }

    /// 「想」的倒数：在 offsets（秒）处各震一下，最后的数值更强
    static func countdown(offsets: [Double], lastStrong: Bool = true) {
        guard enabled else { return }
        if let e = engine, (try? e.start()) != nil {
            var events: [CHHapticEvent] = []
            for (i, t) in offsets.enumerated() {
                let strong = lastStrong && i == offsets.count - 1
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: strong ? 1.0 : 0.9),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: strong ? 0.65 : 0.55),
                ], relativeTime: t))
            }
            if let p = try? CHHapticPattern(events: events, parameters: []),
               let player = try? e.makeAdvancedPlayer(with: p) {
                retain(player)
                if (try? player.start(atTime: CHHapticTimeImmediate)) != nil { return }
                release(player)
            }
        }
        // 回落：按 offsets 逐下排 UIKit 反馈（不能同帧连打）
        let gen = scheduleGeneration
        for (i, t) in offsets.enumerated() {
            let strong = lastStrong && i == offsets.count - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                guard gen == scheduleGeneration else { return }
                if strong { heavy.impactOccurred() } else { light.impactOccurred() }
            }
        }
    }

    /// 唱的阶段每拍轻震：offsets 为相对开口时刻的秒数，第一拍（开口）稍重，其余轻震。
    /// 只用震动不用节拍音，避免声音被麦克风拾入干扰音高检测。
    static func beats(offsets: [Double]) {
        guard beatEnabled, !offsets.isEmpty else { return }
        if let e = engine, (try? e.start()) != nil {
            var events: [CHHapticEvent] = []
            for (i, t) in offsets.enumerated() {
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: i == 0 ? 0.9 : 0.55),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: i == 0 ? 0.6 : 0.4),
                ], relativeTime: t))
            }
            if let p = try? CHHapticPattern(events: events, parameters: []),
               let player = try? e.makeAdvancedPlayer(with: p) {
                retain(player)
                if (try? player.start(atTime: CHHapticTimeImmediate)) != nil { return }
                release(player)
            }
        }
        // 回落：逐拍排 UIKit 轻震，可被 cancelScheduled() 作废
        let gen = scheduleGeneration
        for (i, t) in offsets.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                guard gen == scheduleGeneration, beatEnabled else { return }
                if i == 0 { light.impactOccurred(intensity: 0.9) }
                else { softGen.impactOccurred(intensity: 0.6) }
            }
        }
    }

    private static func retain(_ player: CHHapticAdvancedPatternPlayer) {
        activePlayers.append(player)
        player.completionHandler = { _ in
            Task { @MainActor in release(player) }
        }
    }
    private static func release(_ player: CHHapticAdvancedPatternPlayer) {
        activePlayers.removeAll { $0 === player }
    }

    /// 倒数每一下
    static func tick() { if enabled { transient(intensity: 0.9, sharpness: 0.55) } }
    /// 倒数到 0：开口
    static func strong() { if enabled { transient(intensity: 1.0, sharpness: 0.65) } }
    /// 唱进合格范围
    static func soft() { if enabled { softGen.impactOccurred(intensity: 0.7) } }
    static func success() { if enabled { notify.notificationOccurred(.success) } }
    static func warning() { if enabled { notify.notificationOccurred(.warning) } }
    static func error() { if enabled { notify.notificationOccurred(.error) } }
}
