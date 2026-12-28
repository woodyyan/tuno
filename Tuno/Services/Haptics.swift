import UIKit

/// 触感反馈（设置里可关）。
@MainActor
enum Haptics {
    static var enabled: Bool { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let notify = UINotificationFeedbackGenerator()

    /// 倒数每一下
    static func tick() { if enabled { light.impactOccurred() } }
    /// 倒数到 0：开口
    static func strong() { if enabled { heavy.impactOccurred(intensity: 1) } }
    /// 唱进合格范围
    static func soft() { if enabled { softGen.impactOccurred(intensity: 0.7) } }
    static func success() { if enabled { notify.notificationOccurred(.success) } }
    static func warning() { if enabled { notify.notificationOccurred(.warning) } }
    static func error() { if enabled { notify.notificationOccurred(.error) } }
}
