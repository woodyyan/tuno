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
        e?.isAutoShutdownEnabled = false   // 频繁自动关机再启动会拖慢第一下
        e?.stoppedHandler = { _ in }
        return e
    }()

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let notify = UINotificationFeedbackGenerator()

    /// 启动引擎并预热 Taptic Engine（进入练习 / 切到「想」之前调用）
    static func prepare() {
        guard enabled else { return }
        if let e = engine { try? e.start() }
        light.prepare(); heavy.prepare(); softGen.prepare()
    }

    /// 单次瞬态振动
    static func transient(intensity: Float, sharpness: Float) {
        if let e = engine {
            try? e.start()
            let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: 0)
            if let p = try? CHHapticPattern(events: [event], parameters: []),
               let player = try? e.makePlayer(with: p) {
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }
        // 回落：UIKit
        if intensity >= 0.8 { heavy.impactOccurred(intensity: CGFloat(intensity)) }
        else { light.impactOccurred(intensity: CGFloat(max(0.5, intensity))) }
    }

    /// 「想」的倒数：在 offsets（秒）处各震一下，最后的数值更强
    static func countdown(offsets: [Double], lastStrong: Bool = true) {
        guard enabled else { return }
        if let e = engine {
            try? e.start()
            var events: [CHHapticEvent] = []
            for (i, t) in offsets.enumerated() {
                let strong = lastStrong && i == offsets.count - 1
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: strong ? 1.0 : 0.75),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: strong ? 0.65 : 0.4),
                ], relativeTime: t))
            }
            if let p = try? CHHapticPattern(events: events, parameters: []),
               let player = try? e.makePlayer(with: p) {
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }
        offsets.forEach { _ in light.impactOccurred() }
    }

    /// 倒数每一下
    static func tick() { if enabled { transient(intensity: 0.75, sharpness: 0.4) } }
    /// 倒数到 0：开口
    static func strong() { if enabled { transient(intensity: 1.0, sharpness: 0.65) } }
    /// 唱进合格范围
    static func soft() { if enabled { softGen.impactOccurred(intensity: 0.7) } }
    static func success() { if enabled { notify.notificationOccurred(.success) } }
    static func warning() { if enabled { notify.notificationOccurred(.warning) } }
    static func error() { if enabled { notify.notificationOccurred(.error) } }
}
